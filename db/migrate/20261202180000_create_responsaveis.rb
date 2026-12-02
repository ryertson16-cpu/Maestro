class CreateResponsaveis < ActiveRecord::Migration[8.1]
  def change
    create_table :responsaveis do |t|
      t.string :nome, null: false
      t.string :cpf, null: false
      t.string :telefone
      t.string :email
      t.string :password_digest, null: false
      t.boolean :must_change_password, null: false, default: true
      t.integer :session_version, null: false, default: 0
      t.datetime :last_sign_in_at
      t.string :last_sign_in_ip
      t.timestamps
    end
    add_index :responsaveis, :cpf, unique: true

    create_table :responsavel_alunos do |t|
      t.references :responsavel, null: false, foreign_key: { to_table: :responsaveis }
      t.references :portal_account, null: false, foreign_key: true
      t.string :parentesco, null: false
      t.timestamps
    end
    add_index :responsavel_alunos, %i[responsavel_id portal_account_id],
              unique: true,
              name: "index_responsavel_alunos_on_par"
  end
end
