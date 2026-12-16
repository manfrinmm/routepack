require "rails_helper"

RSpec.describe OrderImport do
  it "rejeita unidades incompatíveis sem criar o pedido e importa pedidos válidos do mesmo lote" do
    organization = Organization.create!(name: "Importação")
    address = organization.addresses.create!(street: "Rua A", number: "1", city: "Cidade", state: "SP", zip_code: "00000-000")
    product = organization.products.create!(name: "Produto", sku: "P")
    package = product.product_packages.create!(name: "Caixa", units_per_package: 6, weight_kg: 1, length_m: 1, width_m: 1, height_m: 1)
    batch = ImportBatch.create!(organization: organization, filename: "pedidos.csv", status: :processing, file_payload: <<~CSV)
      order_number,address_id,product_package_id,quantity,quantity_type
      rejeitado,#{address.id},#{package.id},6,units
      rejeitado,#{address.id},#{package.id},7,units
      aceito,#{address.id},#{package.id},12,units
    CSV

    described_class.new(batch).run

    expect(batch).to be_partial
    expect(batch.diagnostics).to contain_exactly(hash_including("order_number" => "rejeitado"))
    expect(organization.orders.pluck(:order_number)).to eq(["aceito"])
    expect(organization.orders.first.items.first.package_quantity).to eq(2)
    expect(batch.file_payload).to be_nil
  end

  it "lê a primeira aba do XLSX e aceita quantidade inteira em uma célula numérica" do
    organization = Organization.create!(name: "Planilha")
    address = organization.addresses.create!(street: "Rua A", number: "1", city: "Cidade", state: "SP", zip_code: "00000-000")
    product = organization.products.create!(name: "Produto", sku: "P")
    package = product.product_packages.create!(name: "Caixa", units_per_package: 6, weight_kg: 1, length_m: 1, width_m: 1, height_m: 1)
    spreadsheet = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
    relationships = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    package_relationships = "http://schemas.openxmlformats.org/package/2006/relationships"
    strings = OrderImport::HEADERS.map.with_index do |header, index|
      "<c r=\"#{("A".ord + index).chr}1\" t=\"inlineStr\"><is><t>#{header}</t></is></c>"
    end.join
    data = Zip::OutputStream.write_buffer do |file|
      {
        "[Content_Types].xml" => "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"/>",
        "xl/workbook.xml" => "<workbook xmlns=\"#{spreadsheet}\" xmlns:r=\"#{relationships}\"><sheets><sheet name=\"Pedidos\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>",
        "xl/_rels/workbook.xml.rels" => "<Relationships xmlns=\"#{package_relationships}\"><Relationship Id=\"rId1\" Type=\"#{relationships}/worksheet\" Target=\"worksheets/sheet1.xml\"/></Relationships>",
        "xl/styles.xml" => "<styleSheet xmlns=\"#{spreadsheet}\"><cellXfs count=\"1\"><xf numFmtId=\"0\"/></cellXfs></styleSheet>",
        "xl/worksheets/sheet1.xml" => "<worksheet xmlns=\"#{spreadsheet}\"><sheetData>
          <row r=\"1\">#{strings}</row>
          <row r=\"2\"><c r=\"A2\" t=\"inlineStr\"><is><t>P-1</t></is></c>
            <c r=\"B2\"><v>#{address.id}</v></c><c r=\"C2\"><v>#{package.id}</v></c><c r=\"D2\"><v>18</v></c>
            <c r=\"E2\" t=\"inlineStr\"><is><t>units</t></is></c></row>
          </sheetData></worksheet>"
      }.each do |name, contents|
        file.put_next_entry(name)
        file.write(contents)
      end
    end
    batch = ImportBatch.create!(organization: organization, filename: "pedidos.xlsx", status: :processing, file_payload: data.string)

    described_class.new(batch).run

    expect(batch.diagnostics).to be_empty
    expect(batch).to be_complete
    expect(organization.orders.find_by!(order_number: "P-1").items.first.package_quantity).to eq(3)
  end
end
