class AccessLog
  LABELS = {
    "entrou" => "Entrou na conta",
    "viu_aluno" => "Abriu a ficha do aluno",
    "exportou_aluno" => "Exportou o relatório do aluno",
    "exportou_meus_dados" => "Exportou os próprios dados",
    "confirmou_acao" => "Confirmou uma ação do Assistente"
  }.freeze

  def self.record!(professor:, action:, subject: nil, details: {})
    AuditEvent.create!(
      professor: professor,
      action: action,
      subject_type: subject&.class&.name,
      subject_id: subject&.id,
      details: details
    )
  end

  def self.label(action)
    LABELS.fetch(action.to_s, action.to_s.humanize)
  end
end
