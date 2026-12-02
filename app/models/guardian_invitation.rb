class GuardianInvitation < ApplicationRecord
  LIMITE_ABERTOS = 3
  LIMITE_RESPONSAVEIS = 4
  VALIDADE = 7.days

  belongs_to :portal_account
  has_secure_password validations: false

  validates :token, :expires_at, presence: true

  scope :abertos, -> { where(used_at: nil).where("expires_at > ?", Time.current) }

  def self.abrir_para(conta)
    if conta.responsavel_alunos.count >= LIMITE_RESPONSAVEIS
      return { erro: "Este aluno já tem 4 responsáveis." }
    end
    if abertos.where(portal_account: conta).count >= LIMITE_ABERTOS
      return { erro: "Há 3 convites em aberto. Use um deles ou espere vencer." }
    end

    convite = create!(
      portal_account: conta,
      token: SecureRandom.urlsafe_base64(32),
      expires_at: VALIDADE.from_now
    )
    { convite: convite }
  end

  def aberto?
    used_at.nil? && expires_at.future?
  end

  def codigo_pendente?
    used_at.nil? && code_sent_at.present? && code_sent_at >= Responsaveis::Codigo::VALIDADE.ago &&
      (codigo_texto.present? || code_digest.present?)
  end

  def pode_reenviar?
    code_sent_at.blank? || code_sent_at <= Responsaveis::Codigo::ESPERA.ago
  end

  def gerar_codigo!
    update!(
      codigo_texto: Responsaveis::Codigo.frase(tipo: :cadastro),
      code_sent_at: Time.current,
      code_attempts: 0
    )
    codigo_texto
  end

  def limpar_rascunho!
    update!(
      nome: nil,
      cpf: nil,
      email: nil,
      whatsapp: nil,
      parentesco: nil,
      password_digest: nil,
      codigo_texto: nil,
      code_digest: nil,
      code_sent_at: nil,
      code_attempts: 0
    )
  end
end
