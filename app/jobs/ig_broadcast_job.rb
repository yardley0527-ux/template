class IgBroadcastJob < ApplicationJob
  queue_as :default

  def perform(broadcast_id)
    broadcast = IgBroadcast.find_by(id: broadcast_id) or return
    IgBroadcasts::Sender.call(broadcast)
  end
end
