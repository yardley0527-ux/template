# frozen_string_literal: true

# Muse 同步狀態：每個聊天室／自動資料最後一次送進 CRM 是什麼時候，該送沒送標紅色；可以新增、改頻率、刪除
class MuseSyncChannelsController < ApplicationController
  def index
    @rows, @unknown = MuseSyncChannel.statuses
    @counts = @rows.group_by { |r| r[:status] }.transform_values(&:size)
  end

  def create
    c = MuseSyncChannel.new(channel_params.merge(position: (MuseSyncChannel.maximum(:position).to_i + 1)))
    flash[c.save ? :notice : :alert] = c.persisted? ? "已加入「#{c.name}」" : c.errors.full_messages.join("、")
    redirect_to muse_sync_channels_path
  end

  def update
    c = MuseSyncChannel.find(params[:id])
    flash[c.update(channel_params) ? :notice : :alert] = c.errors.any? ? c.errors.full_messages.join("、") : "已更新「#{c.name}」"
    redirect_to muse_sync_channels_path
  end

  def destroy
    c = MuseSyncChannel.find(params[:id])
    c.destroy
    redirect_to muse_sync_channels_path, notice: "已移除「#{c.name}」"
  end

  private

  def channel_params
    params.require(:muse_sync_channel).permit(:name, :kind, :frequency, :due_hour, :record_type)
  end
end
