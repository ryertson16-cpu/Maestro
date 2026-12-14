Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  get "/rails/active_storage/database/:encoded_key/*filename",
      to: "active_storage_database#show",
      as: :rails_database_service
  put "/rails/active_storage/database/:encoded_key",
      to: "active_storage_database#update",
      as: :update_rails_database_service

  namespace :aluno do
    get "entrar", to: "sessions#new", as: :entrar
    post "entrar", to: "sessions#create"
    delete "sair", to: "sessions#destroy", as: :sair
    get "trocar-senha", to: "passwords#edit", as: :trocar_senha
    patch "trocar-senha", to: "passwords#update"
    constraints ->(_request) { Maestro::PortalConfig.responsaveis_ativos? } do
      post "responsaveis/convites", to: "convites#create", as: :convites_responsavel
      delete "responsaveis/convites/:id", to: "convites#destroy", as: :convite_responsavel
    end
    get "agenda.ics", to: "agenda#show", as: :agenda
    delete "responsaveis/:id", to: "responsaveis#destroy", as: :responsavel
    root to: "painel#show"
  end

  namespace :responsavel, module: :portal_responsavel do
    get "entrar", to: "sessions#new", as: :entrar
    post "entrar", to: "sessions#create"
    delete "sair", to: "sessions#destroy", as: :sair
    get "agenda.ics", to: "agenda#show", as: :agenda
    patch "resumo", to: "painel#resumo", as: :resumo
    get "trocar-senha", to: "passwords#edit", as: :trocar_senha
    patch "trocar-senha", to: "passwords#update"
    get "esqueci/status", to: "password_resets#status", as: :status_esqueci
    get "esqueci/outro", to: "password_resets#outro", as: :outro_esqueci
    get "esqueci", to: "password_resets#new", as: :esqueci
    post "esqueci", to: "password_resets#create"
    post "esqueci/reenviar", to: "password_resets#resend", as: :reenviar_esqueci
    post "esqueci/verificar", to: "password_resets#verificar", as: :verificar_esqueci
    post "esqueci/codigo", to: "password_resets#confirm", as: :confirmar_esqueci
    constraints ->(_request) { Maestro::PortalConfig.responsaveis_ativos? } do
      get "convite/:token/status", to: "convites#status", as: :status_convite
      get "convite/:token", to: "convites#show", as: :convite
      post "convite/:token", to: "convites#update"
      post "convite/:token/codigo", to: "convites#confirm", as: :confirmar_convite
      post "convite/:token/senha", to: "convites#senha", as: :senha_convite
      post "convite/:token/reenviar", to: "convites#resend", as: :reenviar_convite
      post "convite/:token/outro", to: "convites#clear", as: :outro_convite
    end
    root to: "painel#show"
  end

  resources :portal_links, path: "vinculos-pendentes", only: :index do
    member do
      post :create_account
      post :attach
    end
  end

  devise_for :professors,
             controllers: {
               sessions: "professors/sessions",
               registrations: "professors/registrations",
               omniauth_callbacks: "professors/omniauth_callbacks"
             }

  get "/professors/segundo-fator", to: "professors/second_factors#new", as: :professor_second_factor
  post "/professors/segundo-fator", to: "professors/second_factors#create"
  post "/professors/segundo-fator/reenviar", to: "professors/second_factors#resend", as: :resend_professor_second_factor

  get "/meus-dados", to: "access_logs#index", as: :meus_dados
  get "/meus-dados/exportar", to: "access_logs#export", as: :exportar_meus_dados

  post "/professors/oauth/indisponivel",
       to: "professors/oauth_setup#create",
       as: :oauth_unconfigured

  get "/profile", to: redirect("/settings")

  resource :profile,
           only: %i[edit update],
           controller: "profiles" do
    delete :remove_photo, on: :collection
  end

  get "/configuracoes",
      to: "settings#show",
      as: :settings

  patch "/configuracoes/automacoes",
        to: "settings#update_automations",
        as: :update_automation_settings

  resources :automation_notices, only: %i[index show] do
    collection do
      patch :mark_all_read
    end
    member do
      patch :silence
    end
  end

  resource :school,
           only: %i[edit update],
           controller: "schools" do
    delete :remove_crest, on: :collection
  end

  get "/coordenacao/turma", to: "coordination/panels#turma", as: :coordenacao_turma
  get "/coordenacao(.:format)", to: "coordination/panels#show", as: :coordenacao

  resources :courses do
    collection do
      get "areas/:knowledge_area",
          to: "courses#area",
          as: :area
      get :catalog
      post :import_catalog
    end
  end

  resources :school_courses, except: :show do
    member do
      get :edit_disciplines
      patch :update_disciplines
    end
  end

  resources :grade_levels do
    collection do
      post :save_submissions
      get :exam_result
      get :activity_report, defaults: { format: :pdf }
      get :activity_notice
      patch :bulk_status
    end
  end

  resource :online_activity, only: %i[new create] do
    post :preview, on: :collection
  end

  resources :enem_simulados, path: "simulado-enem" do
    member do
      patch :update_key
      post :create_sheet
      post :import_sheets
      get :report, defaults: { format: :pdf }
    end

    resources :sheets,
              controller: "enem_simulado_sheets",
              only: %i[show update destroy] do
      member do
        post :suggest
        post :launch
      end
    end

    resources :pending_cards,
              controller: "enem_pending_cards",
              only: :destroy do
      member do
        post :assign
      end
    end
  end

  resources :classrooms do
    member do
      get :report, defaults: { format: :pdf }
      post :ativar_portal
      post :desativar_portal
      post :gerar_aulas
      get :portal_acessos
    end
  end

  resources :students do
    member do
      get :report, defaults: { format: :pdf }
      post :reset_portal_password
      post :block_portal
      post :unblock_portal
    end
    resources :occurrences,
              controller: "student_occurrences",
              only: %i[create destroy]
    resources :responsaveis, only: :destroy
  end

  get "/activity_tracker",
      to: "activity_trackers#index",
      as: :activity_tracker

  # As rotas de importação devem ficar antes de resources :enrollments
  get "/enrollments/import",
      to: "enrollments#import",
      as: :import_enrollments

  post "/enrollments/import",
       to: "enrollments#import_create",
       as: :import_create_enrollments

  post "/enrollments/importar-lista",
       to: "enrollments#import_list",
       as: :import_list_enrollments

  get "/enrollments/modelo(.:format)",
      to: "enrollments#import_template",
      as: :import_enrollments_template,
      defaults: { format: :xlsx }

  post "/enrollments/modelo",
       to: "enrollments#import_workbook",
       as: :import_enrollments_workbook

  resources :enrollments,
            only: %i[index new create show destroy] do
    member do
      patch :move
      patch :reclaim
      patch :dismiss_from_activities
      patch :dismiss_from_all_activities
      patch :remove_from_classroom
    end

    collection do
      get :bulk_new

      post "bulk_create/:classroom_id",
           to: "enrollments#bulk_create",
           as: :bulk_create
    end
  end

  resources :attendance_records, only: [:index] do
    collection do
      post :save
      post :save_and_export
      post :save_cell
      post :sync
      get :chamada
      get :diary_pdf
    end
  end

  resources :lessons do
    collection do
      post :generate_from_timetable
      get :export
      post :import
      post :preview
    end
    member do
      post :copy
      post :copy_parallels
      get :export
    end
  end

  resources :individual_activities, only: %i[new create]
  resources :questions, except: :show

  get "/correcoes",
      to: "corrections#index",
      as: :corrections

  get "/c",
      to: "public_corrections#gate",
      as: :correction_gate
  post "/c",
       to: "public_corrections#enter"
  get "/c/:pin",
      to: "public_corrections#enter",
      as: :correction_pin
  get "/:card_code",
      to: "public_corrections#open_printed_card",
      constraints: { card_code: /M\d{6}(?:A\d+)?(?:F\d+)?/i },
      as: :printed_card

  get "/g/:token",
      to: "public_corrections#show",
      as: :gabarito

  get "/g/:token/a/:student_id",
      to: "public_corrections#show",
      as: :gabarito_aluno

  post "/g/:token",
       to: "public_corrections#grade",
       as: :gabarito_grade

  post "/g/:token/cartao",
       to: "public_corrections#scan_card",
       as: :gabarito_scan

  resources :activities, only: %i[create update destroy] do
    collection do
      get :export
      post :import
    end

    resources :activity_questions, only: %i[create destroy] do
      member do
        patch :move
      end
    end

    member do
      get :export
      get :sheet, defaults: { format: :pdf }
      get :key_sheet, path: "folha-gabarito", defaults: { format: :pdf }
      get :adapt
      get :assemble, path: "montar"
      get :open_gabarito, path: "abrir-gabarito"
      post :build_exam, path: "montar/prova"
      patch :source_text, path: "montar/texto"
      post :exam_versions, path: "montar/versoes"
      get :correct, path: "corrigir"
      post :grade, path: "corrigir"
      post :scan_cards, path: "cartoes"
      get :results, path: "resultado"
      get :question_result, path: "resultado/questao/:question_id"
      post :reteach, path: "resultado/questao/:question_id/reensino"
      post :recovery_draft, path: "resultado/questao/:question_id/recuperacao"
      post :close_correction, path: "resultado/concluir"
      get :edit_result, path: "resultado/:student_id/editar"
      patch :update_result, path: "resultado/:student_id"
      delete :clear_student_result, path: "resultado/:student_id"
      delete :clear_results, path: "resultado"
      get :grades_export, path: "resultado/notas", defaults: { format: :pdf }
    end

    resources :pending_cards,
              controller: "activity_pending_cards",
              only: :destroy do
      member do
        post :assign
      end
    end
  end

  resources :projects do
    member do
      get :report, defaults: { format: :pdf }
    end

    resources :project_stages, only: %i[create update destroy] do
      member do
        delete :remove_evidence
      end
    end
  end

  resources :grades, only: [:index] do
    collection do
      post :save_bimester_settings
      post :save_grading_policy
      post :close_bimester
    end
  end

  get "/lira",
      to: "lira/chats#show",
      as: :lira

  post "/lira/messages",
       to: "lira/chats#create",
       as: :lira_messages

  post "/lira/actions/:id/confirm",
       to: "lira/actions#confirm",
       as: :confirm_lira_action

  post "/lira/actions/:id/cancel",
       to: "lira/actions#cancel",
       as: :cancel_lira_action

  resources :reminders, only: %i[index create destroy] do
    collection do
      post :due
    end
  end

  get "/whatsapp/webhook",
      to: "lira/whatsapp_webhooks#verify"
  post "/whatsapp/webhook",
       to: "lira/whatsapp_webhooks#receive"

  get "/webhooks/whatsapp",
      to: "lira/whatsapp_webhooks#verify"
  post "/webhooks/whatsapp",
       to: "lira/whatsapp_webhooks#receive"

  get "/monitoring",
      to: "monitoring#index",
      as: :monitoring

  get "/monitoring/busca-ativa",
      to: "monitoring#busca",
      as: :monitoring_busca_ativa

  post "/monitoring/busca-ativa/contato",
       to: "monitoring#registrar_busca",
       as: :monitoring_busca_contato

  post "/monitoring/busca-ativa/email",
       to: "monitoring#enviar_busca",
       as: :monitoring_busca_email

  get "/monitoring/plano",
      to: "monitoring#plan",
      as: :monitoring_plan

  patch "/monitoring/serie",
        to: "monitoring#update_series_goal",
        as: :monitoring_series_goal

  resources :bimester_actions, only: %i[create update destroy]

  post "/monitoring/email_digest",
       to: "monitoring#email_digest",
       as: :email_digest_monitoring

  get "/siage/livro",
      to: "siage_ledgers#index",
      as: :siage_ledger

  get "/siage/livro/planilha",
      to: "siage_exports#ledger",
      as: :siage_ledger_export

  post "/siage/livro/retry",
       to: "siage_ledgers#retry",
       as: :retry_siage_ledger

  patch "/siage/livro/:id/verify",
        to: "siage_ledgers#verify",
        as: :verify_siage_ledger

  patch "/siage/livro/:id/fail",
        to: "siage_ledgers#fail",
        as: :fail_siage_ledger

  patch "/siage/livro/notas/:classroom_id/:bimester/partial",
        to: "siage_ledgers#grade_partial",
        as: :partial_siage_grade_ledger

  patch "/siage/livro/notas/:classroom_id/:bimester/launch",
        to: "siage_ledgers#grade_launch",
        as: :launch_siage_grade_ledger

  patch "/siage/livro/notas/:classroom_id/:bimester/fail",
        to: "siage_ledgers#grade_fail",
        as: :fail_siage_grade_ledger

  post "/siage/extensao/resultado",
       to: "siage/extension_results#create",
       as: :siage_extension_result

  post "/siage/extensao/roster",
       to: "siage/extension_rosters#create",
       as: :siage_extension_roster

  post "/siage/extensao/notas",
       to: "siage/extension_official_grades#create",
       as: :siage_extension_official_grades

  post "/siage/notas/buscar",
       to: "siage/grade_fetches#create",
       as: :fetch_siage_official_grades

  get "/siage/notas/pedido",
      to: "siage/grade_fetches#status",
      as: :siage_grade_fetch_status

  post "/siage/notas/pedidos/:id/confirmar",
       to: "siage/grade_fetches#confirm",
       as: :confirm_siage_grade_fetch

  post "/siage/extensao/andamento",
       to: "siage/grade_fetches#progress",
       as: :siage_extension_progress

  get "/siage/extensao/vinculos",
      to: "siage/extension_bindings#index",
      as: :siage_extension_bindings

  post "/siage/trazer/andamento",
       to: "siage/rosters#start",
       as: :start_siage_roster

  get "/siage/notas",
      to: "siage/official_grades#show",
      as: :siage_official_grades

  post "/siage/notas",
       to: "siage/official_grades#create"

  post "/siage/notas/leituras",
       to: "siage/official_grade_readings#create",
       as: :siage_official_grade_readings

  post "/siage/notas/confirmar",
       to: "siage/official_grades#apply",
       as: :apply_siage_official_grades

  post "/siage/notas/cancelar",
       to: "siage/official_grades#cancel",
       as: :cancel_siage_official_grades

  get "/siage/notas/divergencias",
      to: "siage/official_grades#divergences",
      as: :siage_official_grade_divergences

  get "/siage/trazer",
      to: "siage/rosters#show",
      as: :siage_roster

  get "/siage/trazer/status",
      to: "siage/rosters#status",
      as: :siage_roster_status

  post "/siage/trazer",
       to: "siage/rosters#apply",
       as: :apply_siage_roster

  get "/siage/trazer/conferir",
      to: "siage/rosters#compare",
      as: :siage_roster_compare

  patch "/siage/trazer/conferir/:id/mover",
        to: "siage/rosters#move",
        as: :move_siage_roster_student

  patch "/siage/trazer/conferir/:id/remover",
        to: "siage/rosters#detach",
        as: :detach_siage_roster_student

  get "/horario",
      to: "timetables#show",
      as: :timetable

  post "/horario",
       to: "timetables#create"

  get "/horario/aulas",
      to: "timetables#slots",
      as: :timetable_slots

  post "/horario/gerar-semana",
       to: "timetables#generate_week",
       as: :generate_timetable_week

  post "/horario/gerar-dia",
       to: "timetables#generate_day",
       as: :generate_timetable_day

  get "/calendario",
      to: "school_calendars#show",
      as: :school_calendar

  post "/calendario/dias",
       to: "school_calendars#create_day",
       as: :school_calendar_days

  post "/calendario/feriados",
       to: "school_calendars#apply_holidays",
       as: :apply_school_calendar_holidays

  post "/calendario/see",
       to: "school_calendars#import_see",
       as: :import_school_calendar_see

  post "/calendario/gerar-aulas",
       to: "school_calendars#generate_lessons",
       as: :generate_school_calendar_lessons

  post "/calendario/aula-horario",
       to: "school_calendars#create_lesson_from_timetable",
       as: :school_calendar_timetable_lesson

  post "/calendario/horarios",
       to: "school_calendars#create_entry",
       as: :school_calendar_entries

  delete "/calendario/horarios/:id",
         to: "school_calendars#destroy_entry",
         as: :school_calendar_entry

  delete "/calendario/dias/:id",
         to: "school_calendars#destroy_day",
         as: :school_calendar_day

  get "/fechamento",
      to: "bimester_closings#show",
      as: :bimester_closing

  post "/fechamento",
       to: "bimester_closings#close"

  resources :council_notes, only: %i[index update] do
    collection do
      post :generate
      patch :update_all
    end
  end

  resources :lesson_plan_templates, except: :show

  get "/manifest.json", to: "pwa#manifest"
  get "/service-worker.js", to: "pwa#service_worker"

  get "/siage",
      to: "siage_exports#help",
      as: :siage_help

  get "/siage/abrir",
      to: "siage_exports#open",
      as: :siage_open

  get "/siage/lessons/:lesson_id",
      to: "siage_exports#lesson",
      as: :siage_lesson_export

  get "/siage/attendance",
      to: "siage_exports#attendance",
      as: :siage_attendance_export

  get "/siage/grades",
      to: "siage_exports#grades",
      as: :siage_grades_export

  get "/siage/classrooms/:classroom_id/lessons",
      to: "siage_exports#classroom_lessons",
      as: :siage_classroom_lessons_export

  get "/grades/report",
      to: "grades#report",
      as: :grades_report

  get "/grades/media-anual",
      to: "grades#annual_report",
      as: :annual_grades_report

  get "/grades/media-anual/aviso",
      to: "grades#annual_notice",
      as: :annual_grades_notice

  get "/grades/recuperacao-final",
      to: "grades#final_recovery",
      as: :final_recovery_grades

  post "/grades/recuperacao-final",
       to: "grades#save_final_recovery",
       as: :save_final_recovery_grades

  post "/grades/:classroom_id/students/:student_id/recovery",
       to: "grades#save_recovery",
       as: :save_recovery_grade

  get "/monitoring/classrooms/:classroom_id/activities/:activity_id/students/:student_id/result",
       to: "monitoring#activity_result",
       defaults: { format: :pdf },
       as: :monitoring_activity_result

  post "/monitoring/import_results",
       to: "monitoring#import_results",
       as: :import_monitoring_results

  post "/monitoring/confirm_results",
       to: "monitoring#confirm_results",
       as: :confirm_monitoring_results

  get "/",
      to: "marketing#home",
      as: :marketing_home,
      constraints: ->(request) { request.env["warden"]&.user(:professor).blank? }

  get "/baixar", to: "marketing#download", as: :download_maestro
  get "/baixar/extensao-siage",
      to: "marketing#siage_extension",
      as: :download_siage_extension

  get "/gestao", to: "platform/desk#show", as: :platform_desk
  get "/gestao/exportar", to: "platform/desk#export", as: :platform_desk_export
  get "/gestao/professores/:id", to: "platform/desk#account", as: :platform_desk_professor
  patch "/gestao/professores/:id/nota",
        to: "platform/desk#update_note",
        as: :platform_desk_professor_note
  patch "/gestao/:professor_id",
        to: "platform/desk#update",
        as: :platform_desk_account

  get "/i/:code", to: "billing/referrals#show", as: :indicacao
  get "/assinatura", to: "billing/accounts#show", as: :assinatura
  post "/assinatura", to: "billing/accounts#create"

  post "/webhooks/asaas", to: "billing/webhooks#create"

  namespace :api do
    namespace :v1 do
      get "desk/health", to: "desk#health"
      get "desk/product", to: "desk#product"
      get "desk/professor", to: "desk#professor"
      post "desk/messages", to: "desk#create_message"
    end
  end

  get "/empresa",
      to: "legal#home",
      as: :company

  get "/privacidade",
      to: "legal#privacy",
      as: :privacy_policy

  get "/exclusao-de-dados",
      to: "legal#data_deletion",
      as: :data_deletion

  root "dashboard#index"

  mount LetterOpenerWeb::Engine, at: "/letter_opener" if Rails.env.development?
end