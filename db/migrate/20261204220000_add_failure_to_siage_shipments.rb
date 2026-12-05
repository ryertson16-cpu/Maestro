class AddFailureToSiageShipments < ActiveRecord::Migration[8.1]
  def change
    add_column :siage_shipments, :failure_code, :string
    add_column :siage_shipments, :failure_detail, :text
  end
end
