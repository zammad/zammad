# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class ExcelSheet

  CONTENT_TYPE = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'.freeze

  def initialize(title:, header:, records:, locale:, timezone: nil)

    require 'write_xlsx' # Only load this gem when it is really used.

    @title           = title
    @header          = header
    @records         = records
    @timezone        = timezone.presence || Setting.get('timezone_default')
    @locale          = locale || Locale.default
    @directory       = File.join(Dir.tmpdir, "excel-export-#{SecureRandom.hex(16)}")
    @current_row     = 0
    @current_column  = 0

    @lookup_cache = {}
  end

  # Generates the spreadsheet and returns it as a File opened for reading.
  #
  # The file is already deleted from disk when it is returned: its data stays
  #   available only until the caller closes the File, and nothing is left
  #   behind if the process dies. Use this in server processes, e.g. to send the
  #   spreadsheet as a download with ApplicationController::HasDownload#send_tempfile,
  #   as it keeps the result out of memory.
  #
  # A spreadsheet can only be generated once per instance.
  def file
    raise "#{self.class}#file can only be called once per instance." if @generated

    @generated = true

    # write_xlsx creates the output and its intermediate files with default permissions.
    FileUtils.mkdir(@directory, mode: 0o700)

    begin
      create_workbook
      gen_header
      gen_rows
      gen_footer

      File.open(File.join(@directory, 'export.xlsx'), 'rb')
    ensure
      FileUtils.rm_rf(@directory)
    end
  end

  # Generates the spreadsheet and returns its content as a String.
  #
  # This keeps the complete spreadsheet in memory, which is fine for scripts and
  #   small exports. Use #file instead wherever the result is passed on as a
  #   file anyway, e.g. for downloads.
  def content
    generated_file = file
    generated_file.read
  ensure
    generated_file&.close
  end

  # In optimization mode, write_xlsx creates its temporary files as soon as a
  #   worksheet is added, so this has to wait until the directory exists.
  def create_workbook
    @workbook   = WriteXLSX.new(File.join(@directory, 'export.xlsx'), tempdir: @directory, optimization: true)
    @worksheet  = @workbook.add_worksheet

    @format_decimal = @workbook.add_format(num_format: '0.00')
    @format_time    = @workbook.add_format(num_format: 'yyyy-mm-dd hh:mm:ss')
    @format_date    = @workbook.add_format(num_format: 'yyyy-mm-dd')

    @format_headline = @workbook.add_format
    @format_headline.set_bold
    @format_headline.set_size(14)
    @format_headline.set_color('black')

    @format_header = @workbook.add_format
    @format_header.set_italic
    @format_header.set_bg_color('gray')
    @format_header.set_color('white')

    @format_footer = @workbook.add_format
    @format_footer.set_italic
    @format_footer.set_color('gray')
    @format_footer.set_size(8)
  end

  def gen_header
    @worksheet.write_string(@current_row, @current_column, @title, @format_headline)
    @worksheet.set_row(0, 18)

    @current_row += 2
    @current_column = 0
    @header.each do |header|
      if header[:width]
        @worksheet.set_column(@current_column, @current_column, header[:width])
      end
      @worksheet.write_string(@current_row, @current_column, header[:display] || header[:name], @format_header)
      @current_column += 1
    end
  end

  def gen_rows
    @records.each do |record|
      gen_row_by_array(record)
    end
  end

  def gen_row_by_array(record)
    @current_row += 1
    @current_column = 0
    record.each do |item|
      begin
        if item.acts_like?(:time) || item.acts_like?(:date)
          value_convert(item, nil, { data_type: 'datetime' })
        elsif item.is_a?(Float) || item.is_a?(BigDecimal)
          value_convert(item, nil, { data_type: 'float' })
        elsif item.is_a?(Integer)
          value_convert(item, nil, { data_type: 'integer' })
        else
          value_convert(item, nil, { data_type: 'string' })
        end
      rescue => e
        Rails.logger.error e
      end
      @current_column += 1
    end
  end

  def gen_row_by_header(record, additional = {})
    @current_row += 1
    @current_column = 0
    @header.each do |header|
      begin
        value_convert(record, header[:name], header, additional)
      rescue => e
        Rails.logger.error e
      end
      @current_column += 1
    end
  end

  def gen_footer
    @current_row += 2
    @worksheet.write_string(@current_row, 0, "#{Translation.translate(@locale, 'Timezone')}: #{@timezone}", @format_footer)
    @workbook.close
  end

  def timestamp_in_localtime(time)
    return if time.blank?

    time.in_time_zone(@timezone).strftime('%F %T') # "2019-08-19 16:21:52"
  end

  def value_lookup(record, attribute, object, additional)
    value = record[attribute.to_sym]
    if attribute[-3, 3] == '_id'
      ref = attribute[0, attribute.length - 3]
      if record.respond_to?(ref.to_sym)
        @lookup_cache[attribute] ||= {}
        return @lookup_cache[attribute][value] if @lookup_cache[attribute][value]

        ref_object = record.send(ref.to_sym)
        ref_name = value
        if ref_object.respond_to?(:fullname)
          ref_name = ref_object.fullname
        elsif ref_object.respond_to?(:name)
          ref_name = ref_object.name
        end
        @lookup_cache[attribute][value] = ref_name
        return ref_name
      end
    end

    # Direct attribute access if no value found yet.
    value = record.try(attribute) if !value

    # if no value exists, check additional values
    if !value && additional && additional[attribute.to_sym]
      value = additional[attribute.to_sym]
    end
    if object[:data_type] !~ %r{^(multi_)?tree_select$} && object[:data_option].present? && object[:data_option]['options'].present?
      display_values = ObjectManager::Attribute.data_options_hash(object[:data_option]['options'])
      value = Array(value).map { |v| display_values[v.to_s] }.join(',')
    end
    if value.is_a?(Array)
      value = value.join(',')
    end
    value
  end

  def value_convert(record, attribute, object, additional = {})
    value = if attribute
              value_lookup(record, attribute, object, additional)
            else
              record
            end
    case object[:data_type]
    when 'boolean', %r{^(multi)?select$}
      @worksheet.write_string(@current_row, @current_column, value) if value.present?
    when 'datetime'
      @worksheet.write_date_time(@current_row, @current_column, timestamp_in_localtime(value), @format_time) if value.present?
    when 'date'
      @worksheet.write_date_time(@current_row, @current_column, value.to_s, @format_date) if value.present?
    when 'integer'
      @worksheet.write_number(@current_row, @current_column, value) if value.present?
    when 'float'
      @worksheet.write_number(@current_row, @current_column, value, @format_decimal) if value.present?
    else
      @worksheet.write_string(@current_row, @current_column, value.to_s) if value.present?
    end
  end

end
