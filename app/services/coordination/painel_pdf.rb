module Coordination
  class PainelPdf
    def initialize(painel)
      @painel = painel
    end

    def render
      Prawn::Document.new(page_size: "A4", margin: 36) do |pdf|
        pdf.text "Maestro Gestão — #{@painel["school"]}", size: 16, style: :bold
        pdf.move_down 4
        pdf.text "Coordenação da escola · #{@painel["bimester"]}º bimestre · #{@painel["generated_on"]}", size: 10
        pdf.move_down 12

        Array(@painel["turmas"]).each do |turma|
          pdf.text "#{turma["name"]} · frequência #{turma["frequency"] || "—"}%", size: 13, style: :bold
          pdf.text "Disciplinas: #{turma["disciplines"].join(", ").presence || "—"}", size: 10
          pdf.move_down 4
          pdf.text "Alunos em risco em duas ou mais disciplinas", size: 11, style: :bold
          if turma["risks"].blank?
            pdf.text "Nenhum.", size: 10
          else
            turma["risks"].each do |aluno|
              pdf.text "#{aluno["name"]} — #{aluno["disciplines"].join(", ")}", size: 10
            end
          end
          if turma["late_calls"].any?
            pdf.move_down 4
            pdf.text "Chamadas atrasadas", size: 11, style: :bold
            turma["late_calls"].each do |item|
              pdf.text "#{item["professor"]} · #{item["discipline"]} · #{item["count"]}", size: 10
            end
          end
          if turma["siage"].any?
            pdf.move_down 4
            pdf.text "SIAGE em aberto", size: 11, style: :bold
            turma["siage"].each do |item|
              pdf.text "#{item["professor"]} · pendentes #{item["pending"]} · falhas #{item["failed"]}", size: 10
            end
          end
          pdf.move_down 12
        end
      end.render
    end
  end
end
