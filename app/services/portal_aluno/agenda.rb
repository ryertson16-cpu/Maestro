module PortalAluno
  class Agenda
    def self.ics(resumo)
      linhas = [
        "BEGIN:VCALENDAR",
        "VERSION:2.0",
        "PRODID:-//Maestro//Portal//PT",
        "CALSCALE:GREGORIAN"
      ]
      resumo[:agenda][:prazos].each do |item|
        dia = item[:data].strftime("%Y%m%d")
        linhas << "BEGIN:VEVENT"
        linhas << "DTSTART;VALUE=DATE:#{dia}"
        linhas << "DTEND;VALUE=DATE:#{(item[:data] + 1).strftime("%Y%m%d")}"
        linhas << "SUMMARY:#{limpar("#{item[:titulo]} · #{item[:disciplina]}")}"
        linhas << "END:VEVENT"
      end
      linhas << "END:VCALENDAR"
      linhas.join("\r\n") + "\r\n"
    end

    def self.limpar(texto)
      texto.to_s.gsub(/[\r\n,;\\]/, " ").squeeze(" ").strip
    end
  end
end