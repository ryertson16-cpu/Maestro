module Council
  class Trend
    LABELS = {
      "melhorou" => "Melhorou",
      "piorou" => "Piorou",
      "estavel" => "Estável"
    }.freeze

    def self.decide(previous, current)
      return if previous.blank? || current.blank?

      votes = %w[average frequency pending].filter_map do |key|
        vote(key, previous[key], current[key])
      end
      return if votes.empty?

      better = votes.count("melhorou")
      worse = votes.count("piorou")
      return "melhorou" if better > worse
      return "piorou" if worse > better

      "estavel"
    end

    PHRASES = {
      "melhorou" => "de melhora",
      "piorou" => "de piora",
      "estavel" => "estável"
    }.freeze

    def self.sentence(previous, current, trend)
      return "Ainda não há bimestre anterior com média, frequência ou entregas para comparar." if trend.blank?

      bits = []
      if previous["average"].present? && current["average"].present?
        bits << "a média passou de #{previous['average']} para #{current['average']}"
      end
      if previous["frequency"].present? && current["frequency"].present?
        bits << "a frequência passou de #{previous['frequency']}% para #{current['frequency']}%"
      end
      if !previous["pending"].nil? && !current["pending"].nil?
        bits << "as entregas em aberto passaram de #{previous['pending']} para #{current['pending']}"
      end

      frase = "Em relação ao #{previous['bimester']}º bimestre, a tendência é #{PHRASES.fetch(trend, trend)}."
      frase += " #{bits.join(' e ').capitalize}." if bits.any?
      frase
    end

    def self.vote(key, before, after)
      return if before.nil? || after.nil?

      delta = after.to_f - before.to_f
      if key == "pending"
        return "melhorou" if delta <= -1
        return "piorou" if delta >= 1

        return "estavel"
      end

      limit = key == "frequency" ? 5 : 0.5
      return "melhorou" if delta >= limit
      return "piorou" if delta <= -limit

      "estavel"
    end
  end
end
