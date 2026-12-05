module Siage
  class FailureCode
    CODES = {
      "session_expired" => "Sessão expirada",
      "class_not_found" => "Turma não encontrada",
      "student_missing" => "Aluno não encontrado",
      "date_out_of_period" => "Data fora do período",
      "field_locked" => "Campo travado",
      "timeout" => "Tempo esgotado",
      "unknown" => "Outro motivo"
    }.freeze

    def self.from(message, explicit = nil)
      code = explicit.to_s
      return code if CODES.key?(code) && code != "unknown"

      classified = classify(message)
      return classified unless classified == "unknown" && CODES.key?(code)

      code.presence || "unknown"
    end

    def self.classify(message)
      text = I18n.transliterate(message.to_s).downcase
      return "unknown" if text.blank?
      return "session_expired" if text.match?(/sessao expir|faca login|login expir|nao autentic|unauthorized|sessao encerr/)
      return "timeout" if text.match?(/timeout|tempo esgot|passou de \d|demorou demais/)
      return "field_locked" if text.match?(/travad|bloquead|ja esta lancad/)
      return "class_not_found" if text.match?(/turma nao|nao achei a turma|classe nao/)
      return "student_missing" if text.match?(/aluno|nao casei|nao achei:/)
      return "date_out_of_period" if text.match?(/fora do periodo|bimestre fech|data inval|periodo encerr/)

      "unknown"
    end

    def self.label(code)
      CODES.fetch(code.to_s, CODES["unknown"])
    end

    def self.groups(rows)
      rows.select { |row| row.status == "failed" }.group_by do |row|
        row.shipment&.failure_code.presence || "unknown"
      end
    end
  end
end
