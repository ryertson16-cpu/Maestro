module Aluno::PainelHelper
  TIPOS_ATIVIDADE = {
    "prova" => "portal-tipo-prova",
    "atividade-avaliativa" => "portal-tipo-prova",
    "simulado-enem" => "portal-tipo-prova",
    "lista-de-exercicios" => "portal-tipo-lista",
    "trabalho-em-grupo" => "portal-tipo-trabalho",
    "visto-no-caderno" => "portal-tipo-visto"
  }.freeze

  def disciplina_portal(classroom)
    PortalAluno::Resumo.disciplina(classroom)
  end

  def plural_portal(quantidade, singular, plural)
    "#{quantidade} #{quantidade == 1 ? singular : plural}"
  end

  def aviso_responsavel(vinculo)
    data = I18n.l(vinculo.created_at.to_date, format: "%d/%m")
    nome = vinculo.responsavel.nome
    if vinculo.parentesco == "outro"
      return "#{nome} foi cadastrado(a) como seu responsável em #{data}"
    end

    feminino = %w[mãe avó].include?(vinculo.parentesco)
    verbo = feminino ? "cadastrada" : "cadastrado"
    artigo = feminino ? "sua" : "seu"
    "#{nome} foi #{verbo} como #{artigo} #{vinculo.parentesco} em #{data}"
  end

  def nota_portal(valor)
    return "—" if valor.blank?

    number_with_precision(valor, precision: 1, separator: ",")
  end

  def rotulo_atividade(grupo, atividade, entrega)
    if %i[a_fazer atrasadas].include?(grupo)
      contagem_prazo(atividade.due_date)
    elsif entrega&.submitted_on.present?
      "entregue em #{l(entrega.submitted_on)}"
    elsif atividade.due_date.present?
      "prazo #{l(atividade.due_date)}"
    end
  end

  def contagem_prazo(data)
    return if data.blank?

    dias = (data - Date.current).to_i
    return "vence hoje" if dias.zero?
    return "vence amanhã" if dias == 1
    return "venceu ontem" if dias == -1
    return "vence em #{dias} dias" if dias.positive?

    "venceu há #{-dias} dias"
  end

  def prazo_perto?(data)
    return false if data.blank?

    (data - Date.current).to_i.between?(0, 2)
  end

  def classe_tipo_atividade(tipo)
    TIPOS_ATIVIDADE[tipo.to_s.parameterize] || "portal-tipo-outro"
  end

  def fora_do_prazo?(atividade, entrega)
    entrega&.submitted_on.present? && atividade.due_date.present? && entrega.submitted_on > atividade.due_date
  end
end
