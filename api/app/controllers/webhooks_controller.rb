class WebhooksController < ApplicationController
  skip_before_action :require_membership
  skip_forgery_protection

  def orders
    integration = Integration.authenticate(request.authorization)
    return render_error("Credencial de integração inválida.", :unauthorized) unless integration

    fields = params.expect(order: [:order_number, :address_id, { items: [%i[product_package_id package_quantity]] }])
    items = fields.delete(:items)
    order = integration.organization.orders.new(fields)
    order.items_attributes = items.map(&:to_h) if items
    Integration.transaction do
      order.save!
      integration.touch(:last_received_at)
    end
    render json: order.as_json(include: :items), status: :created
  end
end
