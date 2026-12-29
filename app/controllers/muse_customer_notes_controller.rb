# frozen_string_literal: true

# aespa 記在客人身上的備註：同事按「已過時」就不再顯示（aespa 重送也不會再跑出來）
class MuseCustomerNotesController < ApplicationController
  def hide
    n = MuseCustomerNote.find(params[:id])
    n.update!(hidden_at: Time.current, hidden_by: current_user&.username)
    redirect_back fallback_location: (n.shopline_customer_id ? customer_path(n.shopline_customer_id) : worklogs_muse_records_path), notice: "已隱藏這條 aespa 備註"
  end
end
