class LessonPlanTemplatesController < ApplicationController
  before_action :authenticate_professor!
  before_action :set_template, only: %i[edit update destroy]

  def index
    @templates = current_professor.lesson_plan_templates.includes(:course).order(:sequence_position, :title)
    @courses = current_professor.courses.active.order(:name)
  end

  def new
    @template = current_professor.lesson_plan_templates.new
    load_form
  end

  def create
    @template = current_professor.lesson_plan_templates.new(template_params)
    if params[:gerar].present?
      Lessons::PlanDraft.fill!(@template)
      load_form
      render :new, status: :ok
      return
    end

    if @template.save
      redirect_to lesson_plan_templates_path, notice: "Plano salvo no banco."
    else
      load_form
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    load_form
  end

  def update
    if params[:gerar].present?
      @template.assign_attributes(template_params)
      Lessons::PlanDraft.fill!(@template)
      load_form
      render :edit, status: :ok
      return
    end

    if @template.update(template_params)
      redirect_to lesson_plan_templates_path, notice: "Plano atualizado."
    else
      load_form
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @template.destroy
    redirect_to lesson_plan_templates_path, notice: "Plano removido."
  end

  private

  def set_template
    @template = current_professor.lesson_plan_templates.find(params[:id])
  end

  def load_form
    @courses = current_professor.courses.active.order(:name)
    @bncc_skills = BnccSkill.order(:code)
  end

  def template_params
    params.require(:lesson_plan_template).permit(
      :title,
      :course_id,
      :theme,
      :objective,
      :content,
      :methodology,
      :evaluation,
      :skills,
      :skill_codes,
      :sequence_position
    )
  end
end
