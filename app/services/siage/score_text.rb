module Siage
  module ScoreText
    module_function

    def parse(value)
      return nil if value.nil?
      return value.to_d if value.is_a?(Numeric)

      texto = value.to_s.strip
      return nil if texto.blank? || texto == "-" || texto == "—"

      texto = texto.tr(".", "").sub(",", ".") if texto.include?(",")
      return nil unless texto.match?(/\A-?\d+(\.\d+)?\z/)

      BigDecimal(texto)
    end
  end
end