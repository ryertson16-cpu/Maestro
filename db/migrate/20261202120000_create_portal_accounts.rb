class CreatePortalAccounts < ActiveRecord::Migration[8.1]
  def change
    create_table :portal_accounts do |t|
      t.string :full_name, null: false
      t.string :login_normalizado, null: false
      t.string :siage_registration
      t.string :school_key, null: false, default: ""
      t.string :password_digest, null: false
      t.boolean :must_change_password, null: false, default: true
      t.boolean :active, null: false, default: true
      t.datetime :last_sign_in_at
      t.string :last_sign_in_ip
      t.timestamps
    end

    add_index :portal_accounts, :login_normalizado
    add_index :portal_accounts, :school_key
    add_index :portal_accounts, :siage_registration
    add_index :portal_accounts, [ :school_key, :siage_registration ],
              unique: true,
              where: "siage_registration IS NOT NULL AND siage_registration != ''",
              name: "index_portal_accounts_on_school_and_siage_registration"

    add_reference :students, :portal_account, foreign_key: true
    add_column :students, :siage_registration, :string
    add_column :students, :portal_link_method, :string
    add_index :students, :siage_registration

    add_column :activity_submissions, :feedback, :text
    add_column :activities, :visible_to_students, :boolean, null: false, default: true

    create_table :portal_acessos do |t|
      t.references :acessavel, polymorphic: true, null: false
      t.string :ip
      t.string :user_agent
      t.timestamps
    end
  end
end
