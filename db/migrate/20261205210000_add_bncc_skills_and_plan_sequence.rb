class AddBnccSkillsAndPlanSequence < ActiveRecord::Migration[8.1]
  def change
    create_table :bncc_skills do |t|
      t.string :code, null: false
      t.string :component, null: false
      t.string :stage, null: false
      t.text :description, null: false
      t.timestamps
    end
    add_index :bncc_skills, :code, unique: true

    add_column :lesson_plan_templates, :skill_codes, :string
    add_column :lesson_plan_templates, :sequence_position, :integer, null: false, default: 0
    add_column :lesson_plan_templates, :evaluation, :text

    reversible do |dir|
      dir.up do
        execute <<~SQL.squish
          UPDATE lesson_plan_templates
          SET sequence_position = (
            SELECT COUNT(*) FROM lesson_plan_templates AS anteriores
            WHERE anteriores.professor_id = lesson_plan_templates.professor_id
              AND anteriores.id <= lesson_plan_templates.id
          )
        SQL

        now = Time.current
        BnccSkillRows::LIST.each do |code, description|
          execute <<~SQL.squish
            INSERT INTO bncc_skills (code, component, stage, description, created_at, updated_at)
            VALUES (
              #{connection.quote(code)},
              #{connection.quote("Ciências da Natureza")},
              #{connection.quote("Ensino médio")},
              #{connection.quote(description)},
              #{connection.quote(now)},
              #{connection.quote(now)}
            )
          SQL
        end
      end
    end
  end

  module BnccSkillRows
    LIST = [
      ["EM13CNT101", "Analisar transformações e conservações de matéria, energia e movimento para prever o comportamento de sistemas no cotidiano e em processos produtivos."],
      ["EM13CNT102", "Prever e avaliar sistemas térmicos que priorizem sustentabilidade e o uso consciente de recursos."],
      ["EM13CNT103", "Avaliar potencialidades e riscos das radiações em equipamentos, saúde, ambiente e geração de energia."],
      ["EM13CNT104", "Avaliar benefícios e riscos de materiais e produtos a partir da composição, da toxicidade e da reatividade."],
      ["EM13CNT105", "Analisar ciclos biogeoquímicos e os efeitos de fenômenos naturais e da ação humana sobre eles."],
      ["EM13CNT106", "Avaliar soluções para geração, transporte, distribuição e consumo de energia elétrica."],
      ["EM13CNT107", "Prever o funcionamento de geradores, motores elétricos, bobinas, baterias e pilhas."],
      ["EM13CNT201", "Comparar explicações sobre o surgimento e a evolução da Vida, da Terra e do Universo."],
      ["EM13CNT202", "Analisar manifestações da vida em diferentes níveis de organização e as condições do ambiente."],
      ["EM13CNT203", "Avaliar efeitos de intervenções nos ecossistemas e na disponibilidade de recursos."],
      ["EM13CNT204", "Explicar e calcular movimentos de objetos na Terra, no Sistema Solar e no Universo."],
      ["EM13CNT205", "Interpretar resultados experimentais com noções de probabilidade e incerteza."],
      ["EM13CNT206", "Discutir a preservação da biodiversidade e os serviços ecossistêmicos."],
      ["EM13CNT207", "Discutir vulnerabilidades das juventudes ligadas a saúde, ambiente e tecnologia."],
      ["EM13CNT301", "Construir questões, hipóteses e experimentos e interpretar modelos e resultados."],
      ["EM13CNT302", "Comunicar resultados de análises, pesquisas e experimentos para públicos variados."],
      ["EM13CNT303", "Interpretar textos de divulgação científica das Ciências da Natureza."],
      ["EM13CNT304", "Debater situações controversas sobre a aplicação de conhecimentos das Ciências da Natureza."],
      ["EM13CNT305", "Investigar combustíveis, máquinas térmicas e seus impactos socioambientais."],
      ["EM13CNT306", "Avaliar riscos de atividades cotidianas com conhecimentos das Ciências da Natureza."],
      ["EM13CNT307", "Analisar propriedades dos materiais para decidir o uso em diferentes aplicações."],
      ["EM13CNT308", "Analisar equipamentos elétricos, eletrônicos e sistemas de automação."],
      ["EM13CNT309", "Analisar a dependência de recursos não renováveis e alternativas de menor impacto."]
    ].freeze
  end
end
