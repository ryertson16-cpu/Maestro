module PortalAccounts
  class EscolasParecidas
    def self.para(professor)
      atual = Nome.school_key(professor.school&.name)
      return [] if atual.blank?

      School.where.not(professor_id: professor.id).pluck(:name).uniq.filter_map do |nome|
        outra = Nome.school_key(nome)
        next if outra.blank? || outra == atual
        next unless parecida?(atual, outra)

        nome
      end
    end

    def self.parecida?(esquerda, direita)
      tokens_a = esquerda.split
      tokens_b = direita.split
      comum = (tokens_a & tokens_b).size
      return true if comum >= 3
      return true if comum >= 2 && (tokens_a.size - tokens_b.size).abs <= 2 && [ tokens_a.size, tokens_b.size ].min >= 3

      menor, maior = [ esquerda, direita ].sort_by(&:length)
      maior.include?(menor) && menor.length >= 12
    end
  end
end
