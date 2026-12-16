require "csv"
require "roo"
require "stringio"

class OrderImport
  class InvalidFile < StandardError; end

  HEADERS = %w[order_number address_id product_package_id quantity quantity_type].freeze
  MAX_ROWS = 5_000
  MAX_UNCOMPRESSED_BYTES = 20.megabytes

  def initialize(batch)
    @batch = batch
    @organization = batch.organization
  end

  def run
    rows = parse_rows
    diagnostics = []
    successful = 0
    rows.group_by { |row| row.fetch("order_number").to_s.strip }.each do |order_number, items|
      begin
        import_order(order_number, items)
        successful += 1
      rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotFound, ActiveRecord::RecordNotUnique, InvalidFile => error
        message = case error
        when ActiveRecord::RecordNotFound then "Endereço ou apresentação não cadastrados na empresa."
        when ActiveRecord::RecordInvalid then error.record.errors.full_messages.join("; ")
        when ActiveRecord::RecordNotUnique then "O pedido já está cadastrado."
        else error.message
        end
        diagnostics << { order_number: order_number, message: message }
      end
    end
    status = diagnostics.empty? ? :complete : (successful.positive? ? :partial : :failed)
    @batch.update!(status: status, total_records: rows.length, diagnostics: diagnostics, file_payload: nil)
  rescue InvalidFile, CSV::MalformedCSVError, EncodingError, Zip::Error, Roo::Error, Nokogiri::XML::SyntaxError => error
    Rails.logger.warn("ImportBatch #{@batch.id}: arquivo inválido (#{error.class}).")
    message = error.is_a?(InvalidFile) ? error.message : "Não foi possível ler o arquivo de pedidos."
    @batch.update!(status: :failed, diagnostics: [{ message: message }], file_payload: nil)
  end

  private

  def parse_rows
    cells = case File.extname(@batch.filename).downcase
    when ".csv"
      source = @batch.file_payload.dup.force_encoding(Encoding::UTF_8)
      raise InvalidFile, "O CSV deve usar UTF-8." unless source.valid_encoding?

      CSV.new(source.delete_prefix("\uFEFF"))
    when ".xlsx"
      workbook
    else
      raise InvalidFile, "Use um arquivo CSV ou XLSX."
    end

    rows = []
    headers = nil
    cells.each do |line|
      if headers.nil?
        headers = line.map { |cell| cell.to_s.strip }
        unless headers.length == HEADERS.length && headers.sort == HEADERS.sort
          raise InvalidFile, "O cabeçalho deve conter: #{HEADERS.join(', ')}."
        end
        next
      end
      next if line.all?(&:blank?)
      raise InvalidFile, "O arquivo excede #{MAX_ROWS} itens." if rows.length >= MAX_ROWS
      raise InvalidFile, "Uma linha não contém todas as colunas." if line.length != headers.length

      rows << headers.zip(line).to_h
    end
    raise InvalidFile, "O arquivo não contém itens." if rows.empty?

    rows
  end

  def workbook
    data = StringIO.new(@batch.file_payload)
    Zip::File.open_buffer(data) do |zip|
      if zip.sum(&:size) > MAX_UNCOMPRESSED_BYTES
        raise InvalidFile, "O tamanho descompactado do XLSX excede o limite."
      end
    end
    data.rewind
    sheet = Roo::Excelx.new(data)
    Enumerator.new do |stream|
      begin
        sheet.each_row_streaming(pad_cells: true) { |row| stream << row.map { |cell| cell&.value } }
      rescue NoMethodError => error
        raise unless error.name == :each_byte && error.receiver.nil?

        raise InvalidFile, "A planilha contém uma célula sem referência de linha e coluna."
      ensure
        sheet.close
      end
    end
  end

  def import_order(order_number, items)
    address_ids = items.map { |item| positive_integer(item.fetch("address_id")) }.uniq
    raise InvalidFile, "Cada pedido deve apontar para um único endereço." unless address_ids.one?

    Order.transaction(requires_new: true) do
      address = @organization.addresses.find(address_ids.first)
      order = @organization.orders.new(order_number: order_number, address: address)
      items.each do |item|
        package = ProductPackage.where(product: @organization.products).find(positive_integer(item.fetch("product_package_id")))
        quantity = positive_integer(item.fetch("quantity"))
        count = case item.fetch("quantity_type").to_s.strip
        when "packages" then quantity
        when "units"
          count, remainder = quantity.divmod(package.units_per_package)
          raise InvalidFile, "A quantidade de unidades não é múltipla da apresentação." unless remainder.zero?

          count
        else
          raise InvalidFile, "O tipo de quantidade deve ser packages ou units."
        end
        order.items.build(product_package: package, package_quantity: count)
      end
      order.save!
    end
  end

  def positive_integer(value)
    text = value.to_s.strip
    text = value.to_i.to_s if value.is_a?(Numeric) && value.finite? && value == value.to_i
    raise InvalidFile, "Identificadores e quantidades devem ser inteiros positivos." unless text.match?(/\A[0-9]{1,10}\z/)

    number = text.to_i
    raise InvalidFile, "Identificador ou quantidade fora dos limites." unless number.between?(1, 2_147_483_647)

    number
  end
end
