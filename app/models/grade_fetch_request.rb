class GradeFetchRequest < ApplicationRecord
  STATUSES = %w[pending running awaiting_link needs_user ready failed].freeze
  STAGES = %w[entering opening_classroom opening_grades reading read].freeze
  PRAZO = 30.seconds

  belongs_to :professor
  belongs_to :classroom, optional: true
  belongs_to :official_grade_import, optional: true

  validates :bimester, inclusion: { in: 1..4 }
  validates :status, inclusion: { in: STATUSES }
  validates :stage, inclusion: { in: STAGES }

  scope :newest, -> { order(created_at: :desc) }
  scope :abertos, -> { where(status: %w[pending running awaiting_link needs_user]) }

  def stage_label
    case stage
    when "entering" then "Entrando no SIAGE"
    when "opening_classroom" then "Abrindo a turma"
    when "opening_grades" then "Abrindo Registro de Avaliações"
    when "reading" then "Lendo #{bimester}º bimestre"
    when "read" then message.presence || "Alunos lidos"
    else stage
    end
  end

  def texto_visivel
    pedacos = [ message.presence || stage_label ]
    [ detail, page_title, page_url ].each do |parte|
      texto = parte.to_s.strip
      pedacos << texto if texto.present? && pedacos.none? { |item| item.include?(texto) }
    end
    pedacos.join(" · ")
  end

  def expire_if_stale!
    return self unless status.in?(%w[pending running])

    if responded_at.blank? && created_at <= 10.seconds.ago
      update!(
        status: "failed",
        message: "A extensão não respondeu. Confira se ela está ativa (versão 4.11.x) e recarregue a página."
      )
      Siage::GradeFetch.anotar(self)
      return self
    end

    return self if stage_started_at.blank? || stage_started_at > PRAZO.ago

    relato = [ detail, page_title, page_url ].map { |parte| parte.to_s.strip }.compact_blank
    update!(
      status: "failed",
      message: relato.any? ? "A etapa passou de 30 segundos. #{relato.join(' · ')}" : "A etapa passou de 30 segundos: #{stage_label}."
    )
    Siage::GradeFetch.anotar(self)
    self
  end
end