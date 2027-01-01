# Agents authenticate with a bearer token only. Cookies are never read, so there is no CSRF surface.
module BearerToken
  private
    def bearer_token_given?
      request.authorization.present?
    end

    def api_token
      return @api_token if defined?(@api_token)

      scheme, value = request.authorization.to_s.split(" ", 2)
      @api_token = (ApiToken.authenticate(value) if scheme&.casecmp?("bearer"))
    end
end
