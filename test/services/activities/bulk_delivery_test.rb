require "test_helper"

class Activities::BulkDeliveryTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "limpeza-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    serie = @professor.grade_levels.create!(name: "1º ano", active: true)
    curso = @professor.courses.create!(name: "Química", knowledge_area: "matematica", active: true)
    @sala = @professor.classrooms.create!(
      name: "1ª B",
      school_year: 2026,
      grade_level: serie,
      course: curso,
      active: true
    )
    @alunos = 2.times.map do |index|
      aluno = @professor.students.create!(name: "Aluno #{index}")
      Enrollment.create!(professor: @professor, student: aluno, classroom: @sala, enrolled_on: Date.new(2026, 2, 10), status: "active")
      aluno
    end
    aula = @professor.lessons.create!(classroom: @sala, course: curso, lesson_date: Date.new(2026, 10, 1), theme: "Lista")
    @atividade = Activity.create!(
      lesson: aula,
      title: "Lista vencida",
      activity_type: "Lista de exercícios",
      due_date: Date.new(2026, 10, 2),
      bimester: 3,
      weight: 1,
      visible_to_students: true
    )
  end

  test "marcar como nao entregue tira a pendencia sem nota" do
    result = Activities::BulkDelivery.new(
      professor: @professor,
      classroom: @sala,
      activity_ids: [ @atividade.id ],
      action: "not_delivered"
    ).call

    assert_equal 2, result.count
    assert_equal [ "not_delivered" ], @atividade.activity_submissions.pluck(:delivery_decision).uniq
    assert @atividade.activity_submissions.all? { |item| item.score.nil? }
    assert @atividade.counts_toward_average_for?(@alunos.first)
  end

  test "dispensar tira a atividade da media" do
    Activities::BulkDelivery.new(
      professor: @professor,
      classroom: @sala,
      activity_ids: [ @atividade.id ],
      action: "waived"
    ).call

    @atividade.reload
    assert_not @atividade.counts_toward_average_for?(@alunos.first)
  end

  test "estender o prazo muda a data da atividade" do
    result = Activities::BulkDelivery.new(
      professor: @professor,
      classroom: @sala,
      activity_ids: [ @atividade.id ],
      action: "extend",
      due_on: "2026-12-20"
    ).call

    assert_equal 1, result.count
    assert_equal Date.new(2026, 12, 20), @atividade.reload.due_date
    assert_equal 0, @atividade.activity_submissions.count
  end
end
