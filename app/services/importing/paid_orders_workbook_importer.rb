require "roo"
require "digest"
require "json"
require "set"
require Rails.root.join("lib/shopline_orders_maintenance_lock") if defined?(Rails)

module Importing
  class PaidOrdersWorkbookImporter
    HEADER_MAP = {
      "訂單號碼" => :order_number,
      "訂單日期" => :order_date,
      "顧客" => :customer_name,
      "商品名稱" => :product_name,
      "付款總金額" => :total_amount,
      "商品結帳價" => :checkout_amount, # ✅ 新增：你要的營收口徑
      "數量" => :quantity,
      "電話號碼" => :phone,
      "付款狀態" => :payment_status,
      "電郵" => :email,
      "ig帳號" => :instagram_account,
      "付款方式" => :payment_method,
      "會員等級" => :membership_level,
      "城市" => :city
    }.freeze

    PROGRESS_EVERY = 500

    def initialize(file_path:, source_year:, source_month: nil, only_payment_status: nil, verbose: true)
      @file_path = file_path
      @source_year = source_year.to_i
      @source_month = source_month&.to_i
      @only_payment_status = only_payment_status
      @verbose = verbose
    end

    # Acquires the shared ShoplineOrdersMaintenanceLock for the entire import
    # (released in an ensure inside try_with_lock) — a rehash or dedupe run
    # in progress holds the same lock, so this fails fast, loudly, and
    # before any ImportRun or row is written, rather than interleaving
    # writes with a maintenance operation that is rewriting the same table.
    # No retry/backoff: this importer is invoked manually via rake by a
    # human operator (see lib/tasks/import_paid_orders.rake) who sees the
    # error directly and can simply re-run once the maintenance window ends.
    def call
      acquired, result = ShoplineOrdersMaintenanceLock.try_with_lock { perform_import }
      return result if acquired

      raise Importing::ImportLockedError,
        "shopline_orders maintenance lock (#{ShoplineOrdersMaintenanceLock::NAME}) is held by a rehash or " \
        "dedupe run — import aborted before any write. Re-run once that finishes."
    end

    private

    def perform_import
      log "[import] start file=#{@file_path} year=#{@source_year} only_payment_status=#{@only_payment_status.inspect}"

      run = ImportRun.create!(
        kind: "paid_orders_workbook",
        file_name: File.basename(@file_path),
        file_checksum: Digest::SHA256.file(@file_path).hexdigest,
        meta: { source_year: @source_year, only_payment_status: @only_payment_status },
        started_at: Time.zone.now
      )

      log "[import] created ImportRun id=#{run.id}"
      log "[import] opening xlsx..."
      book = Roo::Spreadsheet.open(@file_path)
      log "[import] opened sheets=#{book.sheets.inspect}"

      processed = 0
      upserted = 0
      skipped = 0
      error_rows = 0
      duplicate_rows = 0
      # Feeds ShoplineOrder.content_hash's `occurrence:` so two genuinely-
      # identical line items within one order get distinct identities instead
      # of collapsing into one.
      #
      # Occurrence is the position within a run of *consecutive* identical
      # rows, not a running total over the file. Shopline lists a genuinely
      # repeated line back to back (all 108 such groups on production were
      # adjacent), while a block of orders pasted into the workbook twice
      # shows the same line again after other rows in between. Counting the
      # whole file treated that second copy as occurrence 2 and inserted it
      # (6/17, 10/14, 10/24 incidents, 123 rows cleaned 2026-10-27). Now a
      # signature that reappears after a gap is skipped as a duplicate unless
      # its streak exceeds the longest streak already imported this run.
      # max_streaks is scoped to the whole run (not per-sheet) since re-imports
      # of the same file must reproduce the same counts to stay idempotent.
      max_streaks = Hash.new(0)
      prev_signature = nil
      streak = 0
      reappeared = false
      touched_months = Set.new
      unpaid_rows = []

      book.sheets.each do |sheet_name|
        month = sheet_name.to_i
        if month <= 0 || month > 12
          month = @source_month || infer_month_from_filename
          next unless month
        end

        touched_months << month
        log "[import] sheet=#{sheet_name} month=#{month} begin"

        book.default_sheet = sheet_name
        headers = book.row(1).map { |h| h.to_s.strip }
        index = headers.each_with_index.to_h
        last = book.last_row || 1
        prev_signature = nil

        log "[import] sheet=#{sheet_name} rows=#{[last - 1, 0].max}"

        (2..last).each do |row_i|
          processed += 1
          row = book.row(row_i)

          raw = extract_row(row, index)
          order_number = raw[:order_number].to_s.strip

          if order_number.empty?
            prev_signature = nil
            skipped += 1
            progress(run, processed, upserted, skipped, error_rows, sheet_name) if (processed % PROGRESS_EVERY).zero?
            next
          end

          if @only_payment_status && raw[:payment_status].to_s.strip != @only_payment_status
            prev_signature = nil
            skipped += 1
            progress(run, processed, upserted, skipped, error_rows, sheet_name) if (processed % PROGRESS_EVERY).zero?
            next
          end

          # 未付款／付款失敗不進 shopline_orders（很多報表沒篩付款狀態，會灌營收），交給 UnpaidOrders::Ingest
          if UnpaidOrder::STATUSES.include?(raw[:payment_status].to_s.strip)
            prev_signature = nil
            unpaid_rows << raw.merge(order_number: order_number)
            skipped += 1
            progress(run, processed, upserted, skipped, error_rows, sheet_name) if (processed % PROGRESS_EVERY).zero?
            next
          end

          customer = resolve_customer!(raw, run.id)
          payload = build_order_payload(raw, order_number, customer, month)

          signature = [
            order_number,
            ShoplineOrder.normalize_product_name(payload[:product_name]),
            payload[:quantity].to_i,
            ShoplineOrder.format_decimal(payload[:checkout_amount])
          ]
          if signature == prev_signature
            streak += 1
          else
            streak = 1
            reappeared = max_streaks[signature].positive?
          end
          prev_signature = signature

          if reappeared && streak <= max_streaks[signature]
            duplicate_rows += 1
            skipped += 1
            progress(run, processed, upserted, skipped, error_rows, sheet_name) if (processed % PROGRESS_EVERY).zero?
            next
          end
          max_streaks[signature] = streak

          row_hash = ShoplineOrder.content_hash(
            order_number: order_number,
            product_name: payload[:product_name],
            quantity: payload[:quantity],
            checkout_amount: payload[:checkout_amount],
            occurrence: streak
          )

          order = ShoplineOrder.find_or_initialize_by(source_row_hash: row_hash)
          order.assign_attributes(payload.compact)
          order.import_run_id = run.id
          order.raw = raw.compact if order.respond_to?(:raw=)
          order.save!

          upserted += 1
          progress(run, processed, upserted, skipped, error_rows, sheet_name) if (processed % PROGRESS_EVERY).zero?
        rescue => e
          error_rows += 1
          run.add_error("orders sheet=#{sheet_name} row=#{row_i}: #{e.class} - #{e.message}")
          progress(run, processed, upserted, skipped, error_rows, sheet_name) if (processed % PROGRESS_EVERY).zero?
        end

        log "[import] sheet=#{sheet_name} month=#{month} end"
      end

      unpaid_result = nil
      if unpaid_rows.any?
        begin
          unpaid_result = UnpaidOrders::Ingest.call(unpaid_rows, import_run_id: run.id)
          log "[import] unpaid orders: #{unpaid_result[:orders]} order(s) / #{unpaid_result[:cases]} case(s) → unpaid_orders"
        rescue => e
          error_rows += 1
          run.add_error("unpaid orders: #{e.class} - #{e.message}")
        end
      end

      canceled_candidates = touched_months.sort.flat_map do |month|
        Importing::CanceledOrderCandidates.call(year: @source_year, month: month).to_a
      end

      if duplicate_rows.positive?
        log "[import] ⚠ skipped #{duplicate_rows} row(s) that repeat an order line already imported " \
          "earlier in this file (the same orders appear twice in the workbook)"
      end

      if canceled_candidates.any?
        log "[import] ⚠ #{canceled_candidates.size} order(s) still 已付款 in the DB for " \
          "#{touched_months.sort.join(',')}/#{@source_year} but absent from this file " \
          "(likely paid then canceled — review before purging):"
        canceled_candidates.each do |o|
          log "  - #{o.order_number} #{o.customer_name} #{o.product_name} #{o.checkout_amount} (#{o.order_date&.to_date})"
        end
        log "[import] review the list above, then run e.g. " \
          "`bin/rails \"import:purge_canceled_orders[#{@source_year},#{touched_months.sort.first}]\"` per month to remove them."
      end

      run.update!(
        processed_rows: processed,
        upserted_rows: upserted,
        skipped_rows: skipped,
        error_rows: error_rows,
        error_messages: run.error_messages,
        meta: run.meta.merge(
          "duplicate_rows_skipped" => duplicate_rows,
          "unpaid_rows" => unpaid_rows.size,
          "unpaid_orders" => unpaid_result&.dig(:orders),
          "canceled_candidates" => canceled_candidates.map { |o|
            {
              order_number: o.order_number,
              customer_name: o.customer_name,
              product_name: o.product_name,
              checkout_amount: o.checkout_amount&.to_s,
              order_date: o.order_date&.to_date&.to_s
            }
          }
        ),
        finished_at: Time.zone.now
      )

      log "[import] done run_id=#{run.id} processed=#{processed} upserted=#{upserted} skipped=#{skipped} errors=#{error_rows}"
      run
    end

    def infer_month_from_filename
      File.basename(@file_path, ".*")
        .scan(/\b(\d{1,2})\b/)
        .flatten
        .map(&:to_i)
        .find { |n| n >= 1 && n <= 12 }
    end

    def extract_row(row, index)
      out = {}
      HEADER_MAP.each do |header, key|
        i = index[header]
        out[key] = i ? row[i] : nil
      end
      out
    end

    def build_order_payload(raw, order_number, customer, month)
      {
        order_number: order_number,
        product_name: raw[:product_name]&.to_s&.strip,
        email: ShoplineCustomer.normalize_email(raw[:email]),
        instagram_account: ShoplineCustomer.normalize_ig(raw[:instagram_account]),
        payment_status: raw[:payment_status]&.to_s&.strip,
        total_amount: to_decimal(raw[:total_amount]),             # 付款總金額（保留）
        checkout_amount: to_decimal(raw[:checkout_amount]),       # ✅ 商品結帳價（你要拿來算營收）
        quantity: safe_int(raw[:quantity]),
        customer_name: raw[:customer_name]&.to_s&.strip,
        payment_method: raw[:payment_method]&.to_s&.strip,
        order_date: order_date_for(order_number, raw[:order_date]),
        membership_level: raw[:membership_level]&.to_s&.strip,
        city: raw[:city]&.to_s&.strip,                            # ✅ 城市寫進 order
        source_year: @source_year,
        source_month: month,
        shopline_customer_id: customer&.id
      }
    end

    def resolve_customer!(raw, import_run_id)
      email  = ShoplineCustomer.normalize_email(raw[:email])
      phone  = ShoplineCustomer.normalize_phone(raw[:phone])
      ig     = ShoplineCustomer.normalize_ig(raw[:instagram_account])

      customer =
        if email
          ShoplineCustomer.find_or_initialize_by(email: email)
        elsif phone
          # mobile_phone 才是正確欄位
          ShoplineCustomer.find_or_initialize_by(mobile_phone: phone)
        elsif ig
          ShoplineCustomer.find_or_initialize_by(instagram_account: ig)
        end

      return nil unless customer

      # 姓名、IG、城市以會員報表（CustomersReportImporter）為準：訂單上的值是客人每次結帳
      # 隨手填的（常打錯、填 email、用舊帳號），只在會員資料還空白時才拿來補，不覆蓋。
      # 這樣「先匯會員、再匯訂單」也不會把會員報表的 IG 蓋掉。
      customer.assign_attributes(
        full_name:         customer.full_name.presence || raw[:customer_name]&.to_s&.strip.presence,
        email:             email || customer.email,
        mobile_phone:      phone || customer.mobile_phone,
        instagram_account: customer.instagram_account.presence || ig,
        city:              customer.city.presence || raw[:city]&.to_s&.strip.presence
      )
      # membership_level 不從訂單檔回填：訂單上的「會員等級」是下單當下的歷史快照，
      # 重跑舊訂單檔會用過期的卡別覆蓋掉會員報表剛同步好的目前卡別，之前因此讓同一次
      # 真實升降級被 MembershipLevelChange 重複記錄。目前卡別只由 CustomersReportImporter 更新。

      customer.import_run_id = import_run_id if customer.respond_to?(:import_run_id=)
      if customer.respond_to?(:source_row_hash) && customer.source_row_hash.blank?
        customer.source_row_hash = Digest::SHA256.hexdigest(
          JSON.generate(kind: "order_resolved_customer", payload: { email: email, phone: phone, ig: ig })
        )
      end
      customer.raw = (customer.raw || {}).merge(raw.compact) if customer.respond_to?(:raw=)

      customer.save!
      customer
    end

    def progress(run, processed, upserted, skipped, error_rows, sheet_name)
      log "[import] processed=#{processed} upserted=#{upserted} skipped=#{skipped} errors=#{error_rows} (sheet=#{sheet_name})"
      run.update!(
        processed_rows: processed,
        upserted_rows: upserted,
        skipped_rows: skipped,
        error_rows: error_rows,
        error_messages: run.error_messages
      )
    rescue => e
      log "[import] progress_update_failed: #{e.class} - #{e.message}"
    end

    def log(msg)
      puts msg if @verbose
    end

    def to_decimal(v)
      return nil if v.nil?

      # Strip thousands separators ("2,670") before parsing — without this,
      # a comma-formatted cell silently becomes nil instead of a value,
      # which would otherwise change this line's content_hash signature
      # every time the source formatting varies and create a duplicate row.
      cleaned = v.to_s.strip.delete(",")
      return nil if cleaned.blank?

      BigDecimal(cleaned)
    rescue ArgumentError
      nil
    end

    def safe_int(v)
      i = v.to_i
      i <= 0 ? 1 : i
    end

    def to_time(v)
      return nil if v.nil?
      return v if v.is_a?(Time) || v.is_a?(DateTime)
      return v.to_time if v.is_a?(Date)
      Time.zone.parse(v.to_s) rescue nil
    end

    # 訂單號碼內嵌下單時間（#YYYYMMDDHHMMSS…），但那是 UTC 時間；
    # 加 8 小時才是台灣（Asia/Taipei）的下單日期，Excel 的「訂單日期」也是台灣日期。
    # 一律以台灣日期為準，訂單號碼解析不出來才退回 Excel 的值。
    def order_date_for(order_number, raw_date)
      m = order_number.match(/\A#(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})/)
      return to_time(raw_date) unless m

      utc = Time.utc(m[1].to_i, m[2].to_i, m[3].to_i, m[4].to_i, m[5].to_i, m[6].to_i)
      local_date = (utc + 8 * 3600).to_date
      Time.utc(local_date.year, local_date.month, local_date.day)
    rescue ArgumentError
      to_time(raw_date)
    end
  end
end