module Aluno::PainelHelper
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
end
