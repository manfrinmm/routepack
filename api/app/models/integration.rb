class Integration < ApplicationRecord
  belongs_to :organization
  validates :provider, presence: true, uniqueness: { scope: :organization_id }

  def self.authenticate(header)
    token = header.to_s[/\ABearer ([a-zA-Z0-9_-]{43})\z/, 1]
    find_by(token_digest: digest(token), active: true) if token
  end

  def issue_token
    SecureRandom.urlsafe_base64(32).tap { |token| self.token_digest = self.class.digest(token) }
  end

  def self.digest(token) = Digest::SHA256.hexdigest(token)
end
