require "test_helper"

class Coordination::PainelTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    Rails.cache.clear
    @quimica = professor("quimica")
    @fisica = professor("fisica")
    @quimica.create_school!(name: "ECIT Coordenacao")
    @fisica.create_school!(name: "ECIT Coordenacao")
    @quimica.update!(coordinator: true)
    grade_q = @quimica.grade_levels.create!(name: "2º ano")
    grade_f = @fisica.grade_levels.create!(name: "2º ano")
    curso_q = @quimica.courses.create!(name: "Química", knowledge_area: "ciencias_da_natureza", active: true)
    curso_f = @fisica.courses.create!(name: "Física", knowledge_area: "ciencias_da_natureza", active: true)
    @turma_q = @quimica.classrooms.create!(name: "2ª H", school_year: 2026, grade_level: grade_q, course: curso_q, active: true)
    @turma_f = @fisica.classrooms.create!(name: "2ª H", school_year: 2026, grade_level: grade_f, course: curso_f, active: true)
    @maria_q = matricular(@quimica, @turma_q, "MARIA GABRIELA DA SILVA")
    @maria_f = matricular(@fisica, @turma_f, "MARIA GABRIELA DA SILVA")
    @joao = matricular(@quimica, @turma_q, "JOAO SOLO")
    [ Date.new(2026, 12, 1), Date.new(2026, 12, 2) ].each do |dia|
      faltou(@quimica, @maria_q, dia)
      faltou(@fisica, @maria_f, dia)
      faltou(@quimica, @joao, dia)
    end
  end

  test "aluno em risco em duas disciplinas aparece uma vez e o de uma disciplina nao" do
    painel = Coordination::Painel.call(@quimica, on: Date.new(2026, 12, 5))
    turma = painel["turmas"].find { |item| item["name"] == "2ª H" }
    nomes = turma["risks"].map { |aluno| aluno["name"] }

    assert_includes nomes, "MARIA GABRIELA DA SILVA"
    assert_not_includes nomes, "JOAO SOLO"
    assert_equal [ "Física", "Química" ], turma["risks"].first["disciplines"].sort
    assert_equal [ "JOAO SOLO", "MARIA GABRIELA DA SILVA" ], turma["students"].map { |aluno| aluno["name"] }.sort
  end

  private

  def professor(chave)
    Professor.create!(
      name: "Prof #{chave}",
      email: "#{chave}-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
  end

  def matricular(professor, turma, nome)
    aluno = professor.students.create!(name: nome)
    Enrollment.create!(
      professor: professor,
      student: aluno,
      classroom: turma,
      enrolled_on: Date.new(2026, 2, 10),
      status: "active"
    )
  end

  def faltou(professor, enrollment, dia)
    AttendanceRecord.create!(
      professor: professor,
      enrollment: enrollment,
      attendance_date: dia,
      status: "absent"
    )
  end
end
