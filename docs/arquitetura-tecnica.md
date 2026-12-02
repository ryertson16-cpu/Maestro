# Maestro — arquitetura técnica

Este arquivo descreve como o Maestro está construído: linguagens, bancos, peças do sistema e o caminho de um pedido até a tela ou o PDF. O guia de uso do professor continua em `docs/Maestro-guia-do-professor.pdf`.

O código vive no repositório Git, branch `main`. O site público é `https://cadernomaestro.com.br`. O servidor de aplicação em produção é o Render. O banco de produção é PostgreSQL. A máquina de desenvolvimento usa SQLite e não enxerga os dados de produção.

## 1. O que o sistema faz

O Maestro é o caderno do professor. Uma conta é um professor. Em volta dela ficam escola, turmas, alunos, matrículas, aulas, frequência, atividades, provas, notas, projetos e o envio para o SIAGE da rede estadual da Paraíba.

O SIAGE não é o banco do Maestro. O Maestro guarda o caderno. A extensão de navegador lê e escreve no site `professor.see.pb.gov.br` quando o professor manda. A fila do Maestro só é marcada como concluída depois que a extensão confirma.

Projetos escolares não entram na nota do SIAGE. Atraso não é falta. A recuperação não é um conceito global único: cada regra de nota fica no fechamento do bimestre da turma.

## 2. Linguagens e runtime

| Camada | Tecnologia | Onde aparece |
| --- | --- | --- |
| Linguagem do servidor | Ruby 4.0.6 | `.ruby-version` |
| Framework web | Rails 8.1 | `Gemfile`, `config/application.rb` |
| Servidor HTTP | Puma | `config/puma.rb`, `render.yaml` |
| Banco local e de teste | SQLite 3 | `config/database.yml` |
| Banco de produção | PostgreSQL  | gem `pg`, `DATABASE_URL` no Render |
| HTML das telas | ERB | `app/views` |
| Estilo | CSS próprio | `app/assets/stylesheets/application.css` |
| JavaScript do navegador | ES modules, sem empacotador Node | `app/javascript`, `config/importmap.rb` |
| Interatividade | Hotwire: Turbo e Stimulus | gems `turbo-rails` e `stimulus-rails` |
| Assets | Propshaft | gem `propshaft` |
| PDF | Prawn e Prawn Table | `app/services/documents` |
| QR | RQRCode, PNG via ChunkyPNG | `app/services/documents/qr_mark.rb` |
| Leitura de PDF | pdf-reader | importação de calendário e gabaritos |
| Planilhas | RubyZip e CSV | matrículas, exportações SIAGE |
| Imagens | ImageProcessing, com Vips ou MiniMagick | fotos e cartões |
| Testes | Minitest, Capybara e Selenium | pasta `test` |
| Extensão | JavaScript de extensão Chrome, Manifest V3 | pacote “SIAGE Presença Automática” 4.9.5 |
| Fuso e idioma | Brasília, `pt-BR` | `config/application.rb` |

Não há frontend separado em React, Vue ou Next. A página nasce no Rails. O Turbo troca pedaços da página sem recarregar o caderno inteiro. O Stimulus liga comportamento a atributos `data-*` no HTML. O import map diz ao navegador qual arquivo JavaScript carregar. Não existe etapa de `npm run build` para a aplicação web.

O YJIT do Ruby fica desligado no Render (`RUBY_YJIT_ENABLE=0`) para caber no plano atual. Em produção o Puma sobe com `WEB_CONCURRENCY=0` e duas threads (`RAILS_MAX_THREADS=2`). A fila de trabalhos roda dentro do mesmo processo do Puma (`SOLID_QUEUE_IN_PUMA=true`).

## 3. Como um pedido percorre o sistema

1. O navegador chama uma rota em `config/routes.rb`.
2. O controller em `app/controllers` autentica o professor, escolhe a turma corrente e chama um serviço.
3. O serviço em `app/services` aplica a regra: montar prova, calcular nota, ler bolha, gerar PDF, comparar lista do SIAGE.
4. O model em `app/models` grava ou lê o banco via Active Record.
5. A view ERB devolve HTML. Um PDF usa `format.pdf` e Prawn. Um JSON curto responde à extensão ou a um webhook.

A saúde do processo está em `GET /up`. O Render usa esse caminho como health check.

O código de domínio fica em serviços, não espalhado nos controllers. Exemplos: `Activities::Grader`, `Activities::ExamAssigner`, `Siage::RosterImporter`, `Documents::ActivitySheet`, `Lira::Responder`.

## 4. Bancos de dados

### Desenvolvimento e teste

- Arquivo `storage/development.sqlite3`.
- Testes usam `storage/test.sqlite3`, recriado a cada suíte.
- Arquivos enviados (foto, cartão, brasão) ficam em disco, em `storage/`, serviço Active Storage `:local`.
- O cache de desenvolvimento é memória do processo, não o banco.

Um aluno ou uma prova que existe no site público não existe nesse SQLite. Números de aluno e de atividade locais não servem para interpretar um PDF impresso a partir de produção.

### Produção

Quando `DATABASE_URL` existe, as quatro conexões do Rails apontam para o mesmo PostgreSQL:

- `primary`: caderno (alunos, aulas, notas, provas).
- `cache`: Solid Cache (`solid_cache_entries`).
- `queue`: Solid Queue (trabalhos em segundo plano).
- `cable`: Solid Cable (canal em tempo real, tabelas `solid_cable_messages`).

No Render esse banco se chama `maestro-db`, database `maestro`, usuário `maestro`, plano free. O schema é o de `db/schema.rb`, aplicado na build por `bin/render-build.sh`.

Arquivos de produção não vão para S3. O Active Storage usa o serviço `:database`: o binário fica na tabela `active_storage_data`, com metadados em `active_storage_blobs` e `active_storage_attachments`. As rotas próprias estão no topo de `config/routes.rb` (`ActiveStorageDatabase`).

### O que cada grupo de tabelas guarda

- Conta: `professors`, `professor_identities`, `schools`, `subscriptions`, `billing_events`.
- Escola: `courses`, `school_courses`, `course_disciplines`, `grade_levels`, `classrooms`, `students`, `enrollments`, `student_occurrences`.
- Aula e calendário: `lessons`, `lesson_plan_templates`, `timetable_entries`, `school_calendar_days`, `attendance_records`.
- Avaliação: `questions`, `activities`, `activity_questions`, `activity_exam_assignments`, `activity_submissions`, `activity_pending_cards`, `activity_recipients`, `recovery_grades`.
- Notas e conselho: `bimester_settings`, `series_bimester_settings`, `bimester_actions`, `council_notes`.
- ENEM: `enem_simulados`, `enem_simulado_sheets`, `enem_pending_cards`.
- Projetos: `projects`, `project_classrooms`, `project_stages`.
- SIAGE: `siage_shipments`, `siage_classroom_bindings`, `siage_roster_imports`.
- Assistente: `agent_conversations`, `agent_messages`, `desk_messages`, `reminders`, `automation_rules`, `automation_notices`.
- Infra: `solid_queue_*`, `solid_cache_entries`, `solid_cable_messages`, tabelas do Active Storage.

## 5. Modelo do caderno

Um `Professor` é a raiz. Devise cuida de e-mail, senha, sessão e recuperação. Google, Facebook e Instagram entram por OmniAuth (`ProfessorIdentity`). A escola (`School`) é uma por professor e leva o brasão usado nos PDFs.

`Classroom` é a turma. `Student` é o aluno do professor. `Enrollment` liga o aluno à turma. A lista pode entrar por planilha, por colagem ou pela conferência da extensão SIAGE. O Maestro não apaga aluno nem matrícula sozinho.

`Lesson` é a aula do dia, com plano e vínculo de horário. `AttendanceRecord` é a presença daquela aula. Atraso não vira falta.

`Question` é o item do banco (objetiva ou discursiva, habilidade BNCC, figura). `Activity` é a atividade ou a prova montada em cima de uma aula. `ActivityQuestion` é a ordem dos itens. `ActivitySubmission` guarda as respostas e a nota do aluno.

A prova personalizada usa três versões (`Activities::ExamAssigner::DEFAULT_SLOTS`). O sorteio é determinístico: `Random.new(activity.id * 8191 + slot)`. Cada aluno recebe `ActivityExamAssignment` com slot, ordem dos itens e `choice_maps` (letra impressa para letra original). A nota compara a letra original com `correct_letter` do item. A lista do banco na tela de montagem mostra a letra do banco, não a letra impressa na folha daquele aluno. A chave impressa é o PDF “Chave da folha N”.

`GradeLevel` e os fechamentos de bimestre calculam a média da turma. Projetos (`Project`, `ProjectStage`) têm relatório próprio e não alimentam essa média.

## 6. Interface

As telas são HTML ERB com CSS em `application.css`. O JavaScript entra pelo import map. Os módulos principais:

- `application.js` sobe Turbo, Stimulus e os módulos da página.
- `attendance_grid.js` e `attendance_call.js` lançam a frequência. `attendance_offline.js` segura a chamada se a rede cair.
- `qr_scanner.js` e `card_bubbles.js` leem o cartão no celular.
- `correction_page.js` e `correction.js` acompanham a correção no computador.
- `lira_chat.js` é o chat da Lira.
- `siage_roster.js` acompanha a puxada da lista.
- `command_palette.js`, `nav_menu.js`, `theme.js`, `toasts.js` são a casca da interface.

Não há API REST pública para um aplicativo móvel separado. O celular do professor abre as mesmas páginas, em especial o gabarito em `/g/:token`.

## 7. Prova, PDF, QR e leitura de bolhas

### Impressão

`Documents::ActivitySheet` gera o PDF da prova com Prawn. A folha do aluno traz as questões da versão dele. No fim, os cartões-resposta saem compactos, quatro por página A4 (dois por dois). Cada cartão tem quatro quadrados pretos nos cantos, a grade de bolhas A–E e um QR preto sólido.

O QR da página de montagem é só um endereço, `/g/{correction_token}`. Ele abre o site e não diz qual aluno é. O QR impresso no cartão é outro: `Corrections::CardCode` grava `M{pin de 6 dígitos}A{id do aluno}`. O pin reserva a prova (`correction_pin`). O id aponta o aluno no banco de produção.

`Documents::QrMark` desenha o PNG do QR em preto e branco, 8 bits, 640 pixels, margem de 4 módulos. O PDF pinta o QR em preto (`000000`), não em cinza.

Outros PDFs seguem o mesmo miolo Prawn e o timbre em `Documents::Letterhead`: diário, boletim do aluno, ata, relatório de prova, plano de ação, lista da turma.

### Correção no celular

O fluxo público está em `PublicCorrectionsController`:

- `/c` pede o pin de 6 dígitos.
- `/g/:token` abre a prova. Com `student_id`, abre o aluno.
- `POST /g/:token/cartao` recebe a foto.
- `POST /g/:token` lança a nota marcada na tela.

No telefone, `qr_scanner.js` monta a foto e chama `readPrintedCard` em `card_bubbles.js`. A leitura prefere os quatro cantos do QR (jsQR, arquivo em `/vendor/jsqr.min.js`) e cai nos quadrados dos cantos se o QR não aparecer. A homografia projeta a grade conhecida do cartão (constantes iguais às de `Activities::BubbleGrid`) sobre os pixels. A letra mais escura da questão, se estiver bem mais escura que as outras, é a resposta. A foto do celular é desenhada com a orientação EXIF (`createImageBitmap`).

Essas letras viajam no campo `bubble_answers`. `Activities::AnswerCardIntake` grava a nota se houver respostas suficientes (cerca de metade das objetivas). Com poucas letras, a tela pede conferência. Sem nenhuma letra, a mensagem é “Não li bolhas nítidas…”.

Se o celular não mandar letras, o servidor tenta `Activities::CardBubbleReader` na mesma geometria. JPEG passa por ImageProcessing (Vips, ou MiniMagick se o Vips não existir) e `auto_orient`. Só então, se ainda não houver leitura e a Lira estiver ligada, entra `Activities::AnswerCardVision` (modelo de visão, Gemini ou OpenAI). A nota usa as letras, não a posição dos pontos coloridos do overlay. Esses pontos (`Activities::CardMark`) só ilustram o palpite de coordenada do modelo.

Três versões na mesma turma exigem uma foto de um cartão só. O QR daquele cartão identifica o aluno. A chave da folha dele, não a do banco, é a certa.

No computador, a página de resultado da atividade mostra quem foi identificado. O botão “Apagar correção” apaga `activity_submissions` e `activity_pending_cards` daquela prova.

## 8. SIAGE e a extensão

O host do diário oficial é `professor.see.pb.gov.br`. O Maestro não faz login nesse site pelo servidor. O professor guarda a senha do SIAGE no próprio cadastro. O campo `professors.siage_password` usa Active Record Encryption (`encrypts :siage_password`). A senha não entra no Git, nem em log de parâmetros.

A extensão Chrome “SIAGE Presença Automática”, versão 4.9.5 (`Siage::EXTENSION_VERSION`), roda no navegador do professor, no perfil em que ele já está logado no SIAGE. Ela separa dois trabalhos: a fila de frequência (`job`) e a fila de trazer a turma (`rosterJob` / `rosterHandoff`). O Maestro entrega o payload. A extensão executa no site da rede e devolve o resultado em:

- `POST /siage/extensao/resultado`
- `POST /siage/extensao/roster`

A tela “Trazer do SIAGE” mostra a prévia, compara nomes e só aplica matrícula quando o professor confirma. A planilha do livro de frequência e a de notas saem de `Siage::SpreadsheetBuilder` e `Siage::GradeSpreadsheet`. O status do envio fica em `siage_shipments`.

## 9. Lira

Lira é o assistente dentro do caderno (`/lira`). A conversa fica em `agent_conversations` e `agent_messages`. `Lira::Responder` escolhe o cérebro: regras locais em `Lira::LocalInterpreter`, ou um modelo remoto em `Lira::Brains::OpenAi` e `Lira::Brains::Gemini`, se a chave estiver configurada no ambiente. Sem chave, a visão de cartão e parte do chat ficam desligadas. `Lira.llm_enabled?` é a checagem.

Há webhook de WhatsApp em `/whatsapp/webhook` e `/webhooks/whatsapp`, com jobs `Lira::ProcessWhatsappJob` e `Lira::DeliverWelcomeWhatsappJob`. O envio automático em massa não é o caminho padrão do caderno. O link de telefone da correção também fica desligado em produção (`MAESTRO_PHONE_LINK=0`).

Lembretes (`Reminder`) e automações (`AutomationRule`, `AutomationNotice`) disparam pelo job `Maestro::RunAutomationsJob`, a cada 15 minutos, pela agenda em `config/recurring.yml`.

## 10. Conta, sessão e segredos

- Sessão de professor: Devise, cookie do Rails.
- Senha da conta: digest do Devise, não texto puro.
- Senha do SIAGE: coluna cifrada.
- Chaves de API, `RAILS_MASTER_KEY` e `SECRET_KEY_BASE` ficam no ambiente do Render, não no Git.
- Desenvolvimento lê `.env` pela gem `dotenv-rails`. Esse arquivo não deve ser commitado.
- Cobrança: serviços em `app/services/billing` (Asaas, checkout, webhook). Em produção `MAESTRO_BILLING_ENFORCED` está `false`, então o acesso não é bloqueado por assinatura.
- Filtro de log: `config/initializers/filter_parameter_logging.rb` evita gravar senha e token em texto claro.

## 11. Trabalhos em segundo plano

Solid Queue guarda o trabalho nas tabelas `solid_queue_*` do mesmo Postgres. Os jobs da aplicação:

- `Maestro::RunAutomationsJob`
- `Maestro::DeliverAutomationWhatsappJob`
- `Lira::ProcessWhatsappJob`
- `Lira::DeliverWelcomeWhatsappJob`
- `Enem::IdentifyCardJob`

De hora em hora a produção limpa jobs já terminados. Não há Redis, Sidekiq nem banco separado de fila.

## 12. Publicação

O caminho que está no ar:

1. O código entra no GitHub, branch `main`.
2. O Render, serviço `maestro`, runtime Ruby, executa `./bin/render-build.sh` e sobe `bundle exec puma -C config/puma.rb`.
3. O domínio público é `https://cadernomaestro.com.br` (`MAESTRO_PUBLIC_HOST`).

O `render.yaml` descreve o banco e o serviço web. O plano free não usa `preDeployCommand`. A migração entra na build.

Existe também um `Dockerfile` (Ruby 4.0.6 slim, libvips, libpq, jemalloc) e um `config/deploy.yml` do Kamal. Esse caminho de container não é o que publica o site hoje. O processo em produção é o Ruby nativo do Render.

O JavaScript do gabarito só chega ao celular depois que o Render termina de publicar o commit. Recarregar a página antiga não troca a lógica que ainda está no servidor anterior.

Servidor local: `bin/rails s -b 0.0.0.0`. Isso sobe o SQLite de desenvolvimento, não o caderno de produção.

## 13. Testes e revisão estática

Os testes são Minitest em `test/`. Um exemplo do leitor de cartão:

`bin/rails test test/services/activities/card_bubble_reader_test.rb test/services/activities/answer_card_intake_test.rb`

Capybara e Selenium existem para teste de sistema. Brakeman e bundler-audit estão no grupo de desenvolvimento para revisão de segurança das gems. RuboCop Rails Omakase é o estilo Ruby sugerido. Nada disso roda sozinho a cada push. Não há pipeline de CI descrito no repositório além do build do Render.

## 14. Mapa rápido de pastas

- `app/models` — tabelas e relações.
- `app/controllers` — rotas HTTP, inclusive `public_corrections` e `siage`.
- `app/services` — regra de negócio.
- `app/views` — HTML ERB.
- `app/javascript` — comportamento do navegador.
- `app/jobs` — fila.
- `app/assets/stylesheets` — CSS.
- `config` — rotas, banco, fila, cache, armazenamento, ambiente.
- `db/migrate` e `db/schema.rb` — estrutura do banco.
- `test` — testes.
- `docs` — este arquivo e o guia do professor.
- `bin` — `rails`, build do Render e utilitários.

## 15. O que fica de fora de propósito

- A senha do SIAGE e as chaves de API não vão para o Git.
- O banco local não é cópia do banco de produção.
- A nota de projeto não entra no lançamento de nota do SIAGE.
- A fila do SIAGE não se marca sozinha antes da extensão responder.
- Aluno e matrícula não são apagados sem uma ação do professor.
- O envio automático de WhatsApp e a publicação por Kamal em VPS estão no código ou no desenho, mas não são o caminho usado no site público hoje.
