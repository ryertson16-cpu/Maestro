module StudentsHelper
  CONECTIVOS = %w[da de do das dos e].freeze

  def nome_exibicao(nome)
    nome.to_s.downcase.split.map { |parte| CONECTIVOS.include?(parte) ? parte : parte.capitalize }.join(" ")
  end
end
