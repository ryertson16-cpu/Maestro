require "test_helper"

class Lessons::NameMatcherTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  test "does not treat 2ª H and 2ª I as the same classroom" do
    text = "informações do aluno Breno da turma 2ª H"

    assert Lessons::NameMatcher.classroom_in_text?(text, "2ª H")
    refute Lessons::NameMatcher.classroom_in_text?(text, "2ª I")
    assert_equal ["2", "h"], Lessons::NameMatcher.serie_and_letter("2ª H")
    assert_equal ["2", "i"], Lessons::NameMatcher.serie_and_letter("2ª I")
  end

  test "matches classroom names that include the course after the letter" do
    text = "Breno da 2a H"

    assert Lessons::NameMatcher.classroom_in_text?(text, "2ª H Informática")
    refute Lessons::NameMatcher.classroom_in_text?(text, "2ª I Informática")
  end

  test "matches a full form name to an abbreviated caderno name" do
    livramento = Student.new(name: "MARIA LIVRAMENTO SILVA C. DOS S.")
    beatriz = Student.new(name: "MARIA BEATRIZ VIEIRA CABRAL")
    eduarda = Student.new(name: "MARIA EDUARDA FERREIRA DA COSTA")
    students = [livramento, beatriz, eduarda]

    assert_equal livramento, Lessons::NameMatcher.match_student(
      "Maria Livramento Silva Correia Dos Santos",
      students
    )
    assert_equal beatriz, Lessons::NameMatcher.match_student(
      "Maria Beatriz Vieira Cabral",
      students
    )
    assert_nil Lessons::NameMatcher.match_student("Maria", students)
  end

  test "matches a short form name when the extra tokens belong to one student" do
    ana_costa = Student.new(name: "Ana Beatriz Costa")
    ana_laura = Student.new(name: "Ana Laura Dantas")

    assert_equal ana_costa, Lessons::NameMatcher.match_student("Ana Costa", [ana_costa, ana_laura])
  end

  test "matches when two or three consecutive names agree despite a later spelling miss" do
    clementino = Student.new(name: "MARIA ANDRIELLY PAULINO CLEMENTINO")
    oliviera = Student.new(name: "MIRELLA VITÓRIA FELIX DE OLIVIERA")
    other_maria = Student.new(name: "MARIA VITÓRIA DOS SANTOS GONÇALVES")
    students = [clementino, oliviera, other_maria]

    assert_equal clementino, Lessons::NameMatcher.match_student(
      "Maria Andrielly Paulino Clemetino",
      students
    )
    assert_equal oliviera, Lessons::NameMatcher.match_student(
      "Mirella Vitória Félix de Oliveira",
      students
    )
  end

  test "matches a unique first name in the classroom" do
    wendja = Student.new(name: "WENDJA VITÓRIA FERREIRA DOS SANTOS")
    iris = Student.new(name: "IRIS SOARES PEREIRA DA SILVA")

    assert_equal wendja, Lessons::NameMatcher.match_student("Wendja", [wendja, iris])
  end

  test "matches the professor token as a whole word only" do
    professor = Professor.new(name: "Ryertson Nogueira da Silva", preferred_name: "Ryertson")

    assert Lessons::NameMatcher.professor_in_text?("Ryertson Química", professor)
    refute Lessons::NameMatcher.professor_in_text?("Rian Física", professor)
    refute Lessons::NameMatcher.professor_in_text?("Igor Física", professor)
    refute Lessons::NameMatcher.professor_in_text?("Joalisson Matemática", professor)
  end

  test "lista online com grafia diferente encontra o mesmo aluno do siage" do
    maellyson = Student.new(name: "MAELLYSON KAYKE SOUZA FELIX")
    ludmila = Student.new(name: "LUDMILA DE OLIVEIRA GERÔNIMO")
    july = Student.new(name: "JÚLYA MENDES DE LIMA")
    luciano = Student.new(name: "LUCIANO GABRIEL FERREIRA PROCOPIO")
    adrya = Student.new(name: "ADRYA MIRELLA SILVA DE ARAÚJO")
    manley = Student.new(name: "MANLEY DOS SANTOS GOMES")
    joelysonn = Student.new(name: "JOELYSONN MARTINS ALMEIDA")
    wislane = Student.new(name: "WISLANE MARTINS DE ALMEIDA")
    allisson = Student.new(name: "ALLISSON VITOR DA SILVA")
    students = [maellyson, ludmila, july, luciano, adrya, manley, joelysonn, wislane, allisson]

    assert_equal maellyson, Lessons::NameMatcher.match_student("Maelyton Kayke Souza Felix", students)
    assert_equal ludmila, Lessons::NameMatcher.match_student("Ludimila de Oliveira gerônimo", students)
    assert_equal july, Lessons::NameMatcher.match_student("Jullya Mendes De Lima", students)
    assert_equal luciano, Lessons::NameMatcher.match_student("Luciano Gabryel Ferreira procopio", students)
    assert_equal adrya, Lessons::NameMatcher.match_student("Adrya Mirela Silva de Araújo", students)
    assert_equal manley, Lessons::NameMatcher.match_student("Manry Dos Santos Gomes", students)
    assert_equal joelysonn, Lessons::NameMatcher.match_student("joelyson martins almeida", students)
    assert_equal wislane, Lessons::NameMatcher.match_student("Wesliane Martins de Almeida Nascimento", students)
    assert_equal allisson, Lessons::NameMatcher.match_student("Alisson Vitor", students)
  end

  test "sobrenome em comum nao escolhe outro aluno do siage" do
    gabrielly = Student.new(name: "MARIA GABRIELLY FERREIRA RODRIGUES")
    iracely = Student.new(name: "MARIA IRACELY FERREIRA RODRIGUES")
    allan = Student.new(name: "ALLAN SEVERINO MARINHO DOS SANTOS")
    adler = Student.new(name: "ADLER SEVERINO MARINHO DOS SANTOS")
    brenda = Student.new(name: "BRENDA CAROLINA ARAÚJO DOS SANTOS")
    francisco = Student.new(name: "FRANCISCO HENRIQUE DA SILVA SOUZA")
    adrya = Student.new(name: "ADRYA MIRELLA SILVA DE ARAÚJO")
    students = [gabrielly, iracely, allan, adler, brenda, francisco, adrya]

    assert_equal iracely, Lessons::NameMatcher.match_student("Maria Iracely Ferreira Rodrigues", students)
    assert_equal adler, Lessons::NameMatcher.match_student("Adler Severino Marinho dos Santos", students)
    assert_nil Lessons::NameMatcher.match_student("Marcus Miguel Araújo Dos Santos", students)
    assert_nil Lessons::NameMatcher.match_student("Flávio Henrique Da Silva França", students)
    assert_nil Lessons::NameMatcher.match_student("Jonawerton da Silva Araújo", students)
    assert_nil Lessons::NameMatcher.match_student(
      "Maria Iracely Ferreira Rodrigues",
      [gabrielly, allan, brenda]
    )
  end

  test "does not match a first name shared by two students" do
    ana_costa = Student.new(name: "Ana Beatriz Costa")
    ana_laura = Student.new(name: "Ana Laura Dantas")

    assert_nil Lessons::NameMatcher.match_student("Ana", [ana_costa, ana_laura])
  end
end
