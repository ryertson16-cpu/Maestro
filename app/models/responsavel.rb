class Responsavel < ApplicationRecord
  self.table_name = "responsaveis"

  has_secure_password validations: false

  has_many :responsavel_alunos, dependent: :destroy
  has_many :portal_accounts, through: :responsavel_alunos
  has_many :portal_acessos, as: :acessavel, dependent: :delete_all

  validates :nome, presence: true
  validates :cpf, presence: true, uniqueness: true
  validates :password, length: { minimum: 6 }, allow_nil: true
  validate :cpf_com_digitos

  before_validation :normalizar_cpf

  def self.digitos(valor)
    valor.to_s.gsub(/\D/, "")
  end

  def self.cpf_valido?(valor)
    numeros = digitos(valor)
    return false unless numeros.match?(/\A\d{11}\z/)
    return false if numeros.chars.uniq.one?

    base = numeros.chars.map(&:to_i)
    base[9] == digito(base[0, 9]) && base[10] == digito(base[0, 10])
  end

  def self.digito(numeros)
    fator = numeros.size + 1
    soma = numeros.each_with_index.sum { |numero, indice| numero * (fator - indice) }
    resto = soma % 11
    resto < 2 ? 0 : 11 - resto
  end

  def filhos_visiveis
    portal_accounts.order(:full_name).select { |conta| PortalAccounts::Acesso.turma_no_portal?(conta) }
  end

  def cpf_mascarado
    digitos = cpf.to_s
    return if digitos.length != 11

    "***.#{digitos[3, 3]}.#{digitos[6, 3]}-**"
  end

  def whatsapp_formatado
    Lira::Phone.formatado(whatsapp)
  end

  def email_mascarado
    Responsaveis::Email.mascarar(email)
  end

  def enviar_codigo_de_recuperacao!
    return false if whatsapp.blank?

    update!(
      reset_codigo_texto: Responsaveis::Codigo.frase(tipo: :senha),
      reset_code_digest: nil,
      reset_code_sent_at: Time.current,
      reset_attempts: 0,
      reset_verified_at: nil
    )
    true
  end

  def pode_reenviar_recuperacao?
    reset_code_sent_at.blank? || reset_code_sent_at <= Responsaveis::Codigo::ESPERA.ago
  end

  def recuperacao_verificada?
    reset_verified_at.present? && reset_verified_at >= Responsaveis::Codigo::VALIDADE.ago
  end

  private

  def normalizar_cpf
    self.cpf = self.class.digitos(cpf)
  end

  def cpf_com_digitos
    return if cpf.blank?
    return if self.class.cpf_valido?(cpf)

    errors.add(:cpf, "não é válido")
  end
end
