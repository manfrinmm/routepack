class AccessPolicy < Struct.new(:membership, :resource)
  def organization_read? = !membership.dispatch?
  def organization_write? = membership.administrator?
  def catalog_read? = true
  def catalog_write? = membership.administrator? || membership.planner?
  def fleet_write? = membership.administrator? || membership.coordinator?
  def plan? = !membership.dispatch?
  def approve? = membership.administrator? || membership.coordinator?
end
