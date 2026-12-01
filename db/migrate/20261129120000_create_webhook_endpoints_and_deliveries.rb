# Outgoing webhooks: a user's endpoints (URL + signing secret) and the log of what was
# sent to them. Deliveries keep the exact JSON body that was signed; they reference no
# tender, so Tenders::Archive does not need to know about them.
class CreateWebhookEndpointsAndDeliveries < ActiveRecord::Migration[8.1]
  def change
    create_table :webhook_endpoints do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :url, null: false, limit: 2000
      t.string :description, limit: 100
      t.string :secret, null: false
      t.boolean :active, null: false, default: true
      t.integer :consecutive_failures, null: false, default: 0
      t.datetime :disabled_at
      t.string :disabled_reason
      t.datetime :last_succeeded_at
      t.datetime :last_failed_at

      t.timestamps
    end

    create_table :webhook_deliveries do |t|
      t.references :webhook_endpoint, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.string :event, null: false
      t.uuid :event_id, null: false
      t.text :payload, null: false
      t.string :status, null: false, default: "pending"
      t.integer :attempts, null: false, default: 0
      t.integer :response_code
      t.text :response_body
      t.text :error_message
      t.datetime :last_attempt_at
      t.datetime :next_attempt_at
      t.datetime :completed_at

      t.timestamps
    end
    add_index :webhook_deliveries, %i[ webhook_endpoint_id created_at ]
  end
end
