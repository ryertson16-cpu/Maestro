class AddGradeFetchDiagnostics < ActiveRecord::Migration[8.1]
  def change
    add_column :grade_fetch_requests, :page_url, :string
    add_column :grade_fetch_requests, :page_title, :string
    add_column :grade_fetch_requests, :detail, :text
    add_column :grade_fetch_requests, :responded_at, :datetime
  end
end
