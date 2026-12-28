# frozen_string_literal: true

require "test_helper"
require "tempfile"
require "csv"

module Importing
  class PaidOrdersWorkbookImporterTest < ActiveSupport::TestCase
    HEADERS = %w[訂單號碼 訂單日期 顧客 商品名稱 付款總金額 商品結帳價 數量 電話號碼 付款狀態 電郵 ig帳號 付款方式 會員等級 城市].freeze

    # Roo dispatches by file extension; .csv routes through Roo::CSV, which
    # is enough to exercise the importer's row loop without needing an
    # xlsx-writing gem. Sheet name comes back as "default" (non-numeric), so
    # every call passes source_month: explicitly. Proper CSV quoting matters
    # here — a naive comma-join would corrupt fields like "2,670".
    def import_csv(rows, source_month: 1, source_year: 2026)
      file = Tempfile.new(["orders", ".csv"])
      file.write(CSV.generate_line(HEADERS))
      rows.each { |r| file.write(CSV.generate_line(r)) }
      file.flush

      Importing::PaidOrdersWorkbookImporter.new(
        file_path: file.path, source_year: source_year, source_month: source_month, verbose: false
      ).call
    ensure
      file&.close
    end

    def row(order_number:, product_name:, checkout_amount:, total_amount: "", quantity: 1,
           email: "shadow@example.com", date: "2026-01-15")
      [order_number, date, "測試客", product_name, total_amount, checkout_amount, quantity,
       "", "已付款", email, "", "信用卡", "一般會員", "台北"]
    end

    test "order import does not overwrite the member's IG, name or city from the customers report" do
      ShoplineCustomer.create!(email: "member@example.com", instagram_account: "real_ig",
                               full_name: "會員本名", city: "台中")
      import_csv([[ "#20260115120000901", "2026-01-15", "結帳亂填", "清纖粉2", "", 3683, 1,
                    "", "已付款", "member@example.com", "typo ig", "信用卡", "一般會員", "高雄" ]])

      c = ShoplineCustomer.find_by(email: "member@example.com")
      assert_equal "real_ig", c.instagram_account
      assert_equal "會員本名", c.full_name
      assert_equal "台中", c.city
      # 訂單本身仍保留結帳時填的 IG
      assert_equal "typo ig", ShoplineOrder.find_by(order_number: "#20260115120000901").instagram_account
    end

    test "order import fills IG, name and city when the member has none" do
      ShoplineCustomer.create!(email: "blank@example.com")
      import_csv([[ "#20260115120000902", "2026-01-15", "新客", "清纖粉2", "", 3683, 1,
                    "", "已付款", "blank@example.com", "@New_IG", "信用卡", "一般會員", "高雄" ]])

      c = ShoplineCustomer.find_by(email: "blank@example.com")
      assert_equal "new_ig", c.instagram_account
      assert_equal "新客", c.full_name
      assert_equal "高雄", c.city
    end

    test "total_amount present-then-blank across imports does not create a duplicate row" do
      order_number = "#20260115120000001"
      import_csv([row(order_number: order_number, product_name: "清纖粉2",
                      checkout_amount: 3683, total_amount: 15900)])
      assert_equal 1, ShoplineOrder.where(order_number: order_number).count

      # 較新匯出：同一列，total_amount 變空白（模式 A 的真實觸發條件）
      import_csv([row(order_number: order_number, product_name: "清纖粉2",
                      checkout_amount: 3683, total_amount: "")])

      orders = ShoplineOrder.where(order_number: order_number)
      assert_equal 1, orders.count, "expected the second import to update, not duplicate"
      # 既有非空值不被空白覆蓋（payload.compact 保留舊值）
      assert_equal BigDecimal("15900"), orders.first.total_amount
    end

    test "total_amount blank-then-present across imports fills in the value on the same row" do
      order_number = "#20260115120000002"
      import_csv([row(order_number: order_number, product_name: "私密粉1",
                      checkout_amount: 1980, total_amount: "")])
      assert_nil ShoplineOrder.find_by(order_number: order_number).total_amount

      import_csv([row(order_number: order_number, product_name: "私密粉1",
                      checkout_amount: 1980, total_amount: 8000)])

      orders = ShoplineOrder.where(order_number: order_number)
      assert_equal 1, orders.count
      assert_equal BigDecimal("8000"), orders.first.total_amount
    end

    test "checkout_amount formatting differences across imports do not duplicate" do
      order_number = "#20260115120000003"
      import_csv([row(order_number: order_number, product_name: "代謝錠1", checkout_amount: 2670)])
      import_csv([row(order_number: order_number, product_name: "代謝錠1", checkout_amount: "2,670")])
      import_csv([row(order_number: order_number, product_name: "代謝錠1", checkout_amount: "2670.0")])

      assert_equal 1, ShoplineOrder.where(order_number: order_number).count
    end

    test "quantity formatting differences across imports do not duplicate" do
      order_number = "#20260115120000004"
      import_csv([row(order_number: order_number, product_name: "益生菌1", checkout_amount: 1950, quantity: 2)])
      import_csv([row(order_number: order_number, product_name: "益生菌1", checkout_amount: 1950, quantity: "2")])

      assert_equal 1, ShoplineOrder.where(order_number: order_number).count
    end

    test "different products in the same order create separate rows, not merged" do
      order_number = "#20260115120000005"
      import_csv([
        row(order_number: order_number, product_name: "代謝錠1", checkout_amount: 1000),
        row(order_number: order_number, product_name: "薑黃1", checkout_amount: 1200)
      ])

      assert_equal 2, ShoplineOrder.where(order_number: order_number).count
    end

    test "genuinely repeated identical lines within one order are both kept, not swallowed" do
      order_number = "#20260115120000006"
      import_csv([
        row(order_number: order_number, product_name: "清纖粉2", checkout_amount: 3683),
        row(order_number: order_number, product_name: "清纖粉2", checkout_amount: 3683)
      ])

      assert_equal 2, ShoplineOrder.where(order_number: order_number).count
    end

    test "same content under different order_number is never merged" do
      import_csv([
        row(order_number: "#20260115120000007", product_name: "膠原蛋白1", checkout_amount: 2980),
        row(order_number: "#20260115120000008", product_name: "膠原蛋白1", checkout_amount: 2980)
      ])

      assert_equal 1, ShoplineOrder.where(order_number: "#20260115120000007").count
      assert_equal 1, ShoplineOrder.where(order_number: "#20260115120000008").count
    end

    test "re-importing the identical file twice is idempotent" do
      rows = [
        row(order_number: "#20260115120000009", product_name: "全能3", checkout_amount: 3200, total_amount: 3200),
        row(order_number: "#20260115120000009", product_name: "薑黃1", checkout_amount: 900)
      ]
      import_csv(rows)
      before = ShoplineOrder.count
      import_csv(rows)

      assert_equal before, ShoplineOrder.count
    end

    test "a repeated line's occurrence assignment stays stable across re-imports of the same file" do
      order_number = "#20260115120000010"
      rows = [
        row(order_number: order_number, product_name: "穀胱甘肽1", checkout_amount: 1980),
        row(order_number: order_number, product_name: "穀胱甘肽1", checkout_amount: 1980)
      ]
      import_csv(rows)
      first_pass_ids = ShoplineOrder.where(order_number: order_number).order(:id).pluck(:id)

      import_csv(rows)
      second_pass_ids = ShoplineOrder.where(order_number: order_number).order(:id).pluck(:id)

      assert_equal first_pass_ids, second_pass_ids
      assert_equal 2, second_pass_ids.size
    end

    test "orders pasted twice into the workbook are imported once" do
      a = "#20261024120000001"
      b = "#20261024120000002"
      block = [
        row(order_number: a, product_name: "預購-PDRN5", checkout_amount: 10800, quantity: 2),
        row(order_number: b, product_name: "全能1", checkout_amount: 1880),
        row(order_number: b, product_name: "預購-PDRN1", checkout_amount: 2750)
      ]
      run = import_csv(block + block)

      assert_equal 1, ShoplineOrder.where(order_number: a).count
      assert_equal 2, ShoplineOrder.where(order_number: b).count
      assert_equal 3, run.meta["duplicate_rows_skipped"]
    end

    test "a multi-line order repeated right after itself is imported once" do
      order_number = "#20261014120000001"
      lines = [
        row(order_number: order_number, product_name: "冰晶蕃茄1", checkout_amount: 2880),
        row(order_number: order_number, product_name: "預購-PDRN1", checkout_amount: 2750)
      ]
      import_csv(lines + lines)

      assert_equal 2, ShoplineOrder.where(order_number: order_number).count
    end

    test "genuinely repeated lines keep both rows even when the whole order is pasted twice" do
      order_number = "#20260724120000001"
      lines = [
        row(order_number: order_number, product_name: "冰晶蕃茄10送1", checkout_amount: 22500),
        row(order_number: order_number, product_name: "冰晶蕃茄1", checkout_amount: 0),
        row(order_number: order_number, product_name: "冰晶蕃茄1", checkout_amount: 0)
      ]
      run = import_csv(lines + [row(order_number: "#20260724120000002", product_name: "全能1", checkout_amount: 1880)] + lines)

      assert_equal 3, ShoplineOrder.where(order_number: order_number).count
      assert_equal 3, run.meta["duplicate_rows_skipped"]
    end

    test "a file that later drops the pasted duplicate does not change existing rows" do
      order_number = "#20261024120000003"
      line = row(order_number: order_number, product_name: "預購-PDRN5", checkout_amount: 10800)
      other = row(order_number: "#20261024120000004", product_name: "全能1", checkout_amount: 1880)
      import_csv([line, other])
      ids = ShoplineOrder.where(order_number: order_number).pluck(:id)

      import_csv([line, other, line])

      assert_equal ids, ShoplineOrder.where(order_number: order_number).pluck(:id)
    end

    test "old pre-migration hash rows are not matched by the new formula (documents the compat gap)" do
      # 模擬正式站現有的舊資料：用「已移除」的舊公式（含 total_amount）算出的 hash。
      old_hash = Digest::SHA256.hexdigest(
        JSON.generate(order_number: "#20260115120000011", product_name: "薑黃6",
                      quantity: 1, checkout_amount: "10050.0", total_amount: "15830.0")
      )
      ShoplineOrder.create!(order_number: "#20260115120000011", product_name: "薑黃6",
                            quantity: 1, checkout_amount: 10050, total_amount: 15830,
                            payment_status: "已付款", order_date: 5.days.ago,
                            source_row_hash: old_hash)

      import_csv([row(order_number: "#20260115120000011", product_name: "薑黃6",
                      checkout_amount: 10050, total_amount: 15830)])

      # 新公式算出的 hash 找不到舊列 → 目前會多一列。這正是需要先跑
      # rehash 遷移任務的原因，見 ShopelineOrders::RehashContentIdentity。
      assert_equal 2, ShoplineOrder.where(order_number: "#20260115120000011").count,
        "documents pre-fix state: rehash migration is required before deploying this importer"
    end

    # ── 共用 advisory lock：與 rehash/dedupe 互斥 ─────────────────────

    test "import aborts before any write when the shared maintenance lock is held elsewhere" do
      db_config = ActiveRecord::Base.connection_db_config.configuration_hash
      other = PG.connect(dbname: db_config[:database], host: db_config[:host],
                         port: db_config[:port], user: db_config[:username], password: db_config[:password])
      other.exec("SELECT pg_advisory_lock(hashtext('shopline_orders_write'))")
      begin
        assert_raises(Importing::ImportLockedError) do
          import_csv([row(order_number: "#20260115120000012", product_name: "薑黃6", checkout_amount: 10050)])
        end
      ensure
        other.exec("SELECT pg_advisory_unlock(hashtext('shopline_orders_write'))")
        other.close
      end

      assert_equal 0, ShoplineOrder.where(order_number: "#20260115120000012").count
      assert_equal 0, ImportRun.where(kind: "paid_orders_workbook").count,
        "no ImportRun should be created when the import aborts before starting"
    end

    # ── 取消訂單候選偵測（Shopline 匯出檔沒有取消狀態欄位，取消訂單是直接消失）─

    test "an order present in one import but absent from a later import of the same period is flagged as a candidate" do
      order_number = "#20260115120000020"
      import_csv([row(order_number: order_number, product_name: "薑黃1", checkout_amount: 1780)],
                 source_year: 2026, source_month: 1)

      # 同一年月重新匯入，這次來源檔案裡已經沒有這張訂單了（模擬已取消）
      run = import_csv([row(order_number: "#20260115120000021", product_name: "薑黃1", checkout_amount: 1780)],
                       source_year: 2026, source_month: 1)

      candidates = run.reload.meta["canceled_candidates"]
      assert_equal 1, candidates.size
      assert_equal order_number, candidates.first["order_number"]
    end

    test "an order re-confirmed in a later import of the same period is not flagged as a candidate" do
      order_number = "#20260115120000022"
      import_csv([row(order_number: order_number, product_name: "薑黃1", checkout_amount: 1780)],
                 source_year: 2026, source_month: 1)
      run = import_csv([row(order_number: order_number, product_name: "薑黃1", checkout_amount: 1780)],
                       source_year: 2026, source_month: 1)

      assert_empty run.reload.meta["canceled_candidates"]
    end

    test "candidate detection is scoped to the imported period and does not flag other months" do
      other_month_order = "#20260215120000023"
      import_csv([row(order_number: other_month_order, product_name: "薑黃1", checkout_amount: 1780, date: "2026-02-15")],
                 source_year: 2026, source_month: 2)

      # 匯入一月份的資料，不該把二月份「這次沒出現」的訂單也當成候選
      run = import_csv([row(order_number: "#20260115120000024", product_name: "薑黃1", checkout_amount: 1780)],
                       source_year: 2026, source_month: 1)

      assert_empty run.reload.meta["canceled_candidates"]
      assert ShoplineOrder.exists?(order_number: other_month_order), "other month's order must be untouched"
    end

    test "a normal import (lock free) proceeds and releases the lock afterward" do
      import_csv([row(order_number: "#20260115120000013", product_name: "薑黃6", checkout_amount: 10050)])

      assert_equal 1, ShoplineOrder.where(order_number: "#20260115120000013").count

      # 鎖已釋放：另一個唯讀連線現在應該能立刻取得同一把鎖。
      db_config = ActiveRecord::Base.connection_db_config.configuration_hash
      other = PG.connect(dbname: db_config[:database], host: db_config[:host],
                         port: db_config[:port], user: db_config[:username], password: db_config[:password])
      begin
        acquired = other.exec("SELECT pg_try_advisory_lock(hashtext('shopline_orders_write'))").getvalue(0, 0)
        assert_equal "t", acquired
        other.exec("SELECT pg_advisory_unlock(hashtext('shopline_orders_write'))")
      ensure
        other.close
      end
    end
  end
end
