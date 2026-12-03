class OfficialGrade < ApplicationRecord
  CAMPOS = %i[
    unit1_score unit1_recovery
    unit2_score unit2_recovery
    unit3_score unit3_recovery
    global_recovery period_average
  ].freeze

  belongs_to :student
  belongs_to :classroom
  belongs_to :course, optional: true
  belongs_to :imported_by_professor, class_name: "Professor"

  validates :disciplina, :disciplina_key, :source, :imported_at, presence: true
  validates :bimester, inclusion: { in: 1..4 }
  validates :disciplina_key, uniqueness: { scope: %i[student_id classroom_id bimester] }

  def self.chave(texto)
    Siage::NameKey.for(texto)
  end

  def valores
    CAMPOS.index_with { |campo| self[campo] }
  end
end