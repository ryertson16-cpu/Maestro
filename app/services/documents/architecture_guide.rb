# frozen_string_literal: true

module Documents
  class ArchitectureGuide
    SOURCE = Rails.root.join("docs/arquitetura-tecnica.md")
    OUTPUT = Rails.root.join("docs/Maestro-arquitetura-tecnica.pdf")
    MARK = Rails.root.join("app/assets/images/maestro-m-neon.png")

    def self.write!(path = OUTPUT)
      FileUtils.mkdir_p(File.dirname(path))
      File.binwrite(path, new.render)
      path
    end

    def render
      pdf = Prawn::Document.new(
        page_size: "A4",
        page_layout: :portrait,
        margin: [48, 48, 56, 48],
        info: {
          Title: "Maestro — arquitetura técnica",
          Author: "Maestro",
          Subject: "Linguagens, bancos de dados e caminho técnico do caderno"
        }
      )
      Documents::PdfFont.apply(pdf)
      blocks = parse(File.read(SOURCE))
      cover(pdf, blocks)
      body(pdf, blocks)
      number_pages(pdf)
      pdf.render
    end

    private

    def parse(markdown)
      blocks = []
      paragraph = []
      list = nil
      table = nil

      flush_paragraph = lambda do
        text = paragraph.join(" ").strip
        paragraph.clear
        blocks << { type: :paragraph, text: text } if text.present?
      end

      flush_list = lambda do
        next unless list

        blocks << list
        list = nil
      end

      flush_table = lambda do
        next unless table

        rows = table.reject { |row| row.all? { |cell| cell.match?(/\A:?-+:?\z/) } }
        blocks << { type: :table, rows: rows } if rows.any?
        table = nil
      end

      markdown.each_line do |raw|
        line = raw.rstrip
        if line.start_with?("|")
          flush_paragraph.call
          flush_list.call
          table ||= []
          table << line.split("|")[1..-2].to_a.map { |cell| cell.strip }
          next
        end

        flush_table.call

        if line.blank?
          flush_paragraph.call
          flush_list.call
          next
        end

        if (heading = line.match(/\A(\#{1,3})\s+(.+)\z/))
          flush_paragraph.call
          flush_list.call
          blocks << { type: :heading, level: heading[1].length, text: heading[2].strip }
          next
        end

        if (item = line.match(/\A-\s+(.+)\z/))
          flush_paragraph.call
          list = { type: :list, ordered: false, items: [] } if list.nil? || list[:ordered]
          list[:items] << item[1].strip
          next
        end

        if (item = line.match(/\A\d+\.\s+(.+)\z/))
          flush_paragraph.call
          list = { type: :list, ordered: true, items: [] } if list.nil? || !list[:ordered]
          list[:items] << item[1].strip
          next
        end

        flush_list.call
        paragraph << line.strip
      end

      flush_paragraph.call
      flush_list.call
      flush_table.call
      blocks
    end

    def cover(pdf, blocks)
      pdf.move_down 28
      pdf.image MARK.to_s, fit: [84, 84], position: :center if File.file?(MARK)
      pdf.move_down 16
      pdf.fill_color "5B4BDB"
      pdf.text "MAESTRO", size: 12, style: :bold, align: :center, character_spacing: 3
      pdf.move_down 8
      pdf.fill_color "20263D"
      title = blocks.find { |block| block[:type] == :heading && block[:level] == 1 }
      pdf.text title ? title[:text].sub(/\AMaestro\s+[—-]\s+/, "") : "Arquitetura técnica",
               size: 26, style: :bold, align: :center
      pdf.move_down 8
      pdf.fill_color "707891"
      pdf.text "Linguagens, bancos e caminho técnico do caderno", size: 12, align: :center
      pdf.move_down 4
      pdf.text "SEE-PB  ·  #{I18n.l(Date.current, format: :long)}", size: 10, align: :center
      pdf.move_down 22

      intro = blocks.drop_while { |block| block[:type] != :heading || block[:level] != 1 }
                    .drop(1)
                    .take_while { |block| block[:type] == :paragraph }
      intro.each { |block| paragraph(pdf, block[:text]) }
      pdf.start_new_page
    end

    def body(pdf, blocks)
      started = false
      blocks.each do |block|
        next if block[:type] == :heading && block[:level] == 1
        next if !started && block[:type] == :paragraph

        started = true if block[:type] == :heading && block[:level] == 2
        next unless started

        case block[:type]
        when :heading
          heading(pdf, block[:text], level: block[:level])
        when :paragraph
          paragraph(pdf, block[:text])
        when :list
          list(pdf, block[:items], ordered: block[:ordered])
        when :table
          table(pdf, block[:rows])
        end
      end
    end

    def heading(pdf, text, level:)
      pdf.start_new_page if pdf.cursor < (level == 2 ? 140 : 80)
      pdf.move_down(level == 2 ? 8 : 4)
      pdf.fill_color "5B4BDB"
      pdf.text text, size: level == 2 ? 16 : 12, style: :bold
      pdf.move_down 8
      pdf.stroke_color "E4E0F8"
      pdf.stroke_horizontal_rule if level == 2
      pdf.move_down 10 if level == 2
    end

    def paragraph(pdf, text)
      pdf.fill_color "3A415C"
      pdf.text inline(text), size: 10.5, leading: 4, inline_format: true
      pdf.move_down 8
    end

    def list(pdf, items, ordered:)
      items.each_with_index do |item, index|
        pdf.start_new_page if pdf.cursor < 36
        mark = ordered ? "#{index + 1}." : "•"
        pdf.fill_color "5B4BDB"
        pdf.float { pdf.text mark, size: 10.5, style: :bold }
        pdf.indent(18) do
          pdf.fill_color "3A415C"
          pdf.text inline(item), size: 10.5, leading: 3, inline_format: true
        end
        pdf.move_down 4
      end
      pdf.move_down 6
    end

    def table(pdf, rows)
      pdf.start_new_page if pdf.cursor < 90
      formatted = rows.map { |row| row.map { |cell| inline(cell) } }
      pdf.table(
        formatted,
        header: true,
        width: pdf.bounds.width,
        cell_style: {
          size: 8.5,
          inline_format: true,
          padding: [5, 6, 5, 6],
          borders: [ :bottom ],
          border_color: "E4E7F0",
          text_color: "3A415C",
          valign: :top
        }
      ) do |grid|
        grid.row(0).font_style = :bold
        grid.row(0).text_color = "20263D"
        grid.row(0).background_color = "F4F1FF"
      end
      pdf.move_down 12
    end

    def inline(text)
      escaped = text.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
      escaped
        .gsub(/\*\*(.+?)\*\*/, '<b>\1</b>')
        .gsub(/`([^`]+)`/, '<color rgb="5B4BDB"><b>\1</b></color>')
    end

    def number_pages(pdf)
      pdf.number_pages(
        "Maestro  ·  arquitetura técnica  ·  <page> / <total>",
        at: [pdf.bounds.left, -28],
        width: pdf.bounds.width,
        align: :center,
        size: 8,
        color: "707891"
      )
    end
  end
end
