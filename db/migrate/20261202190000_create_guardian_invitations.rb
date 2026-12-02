class CreateGuardianInvitations < ActiveRecord::Migration[8.1]
  def change
    create_table :guardian_invitations do |t|
      t.references :portal_account, null: false, foreign_key: true
      t.string :token, null: false
      t.datetime :expires_at, null: false
      t.datetime :used_at
      t.string :nome
      t.string :cpf
      t.string :whatsapp
      t.string :parentesco
      t.string :password_digest
      t.string :code_digest
      t.datetime :code_sent_at
      t.integer :code_attempts, null: false, default: 0
      t.timestamps
    end
    add_index :guardian_invitations, :token, unique: true

    add_column :responsaveis, :whatsapp, :string
    add_column :responsaveis, :reset_code_digest, :string
    add_column :responsaveis, :reset_code_sent_at, :datetime
    add_column :responsaveis, :reset_attempts, :integer, null: false, default: 0

    reversible do |dir|
      dir.up do
        execute <<~SQL.squish
          UPDATE responsaveis
          SET whatsapp = telefone
          WHERE (whatsapp IS NULL OR whatsapp = '')
            AND telefone IS NOT NULL
            AND telefone != ''
        SQL
      end
    end
  end
end
