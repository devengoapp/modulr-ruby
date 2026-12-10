# frozen_string_literal: true

require "base64"
require "openssl"
require "faraday"
require "json"

require_relative "api/services"
require_relative "resources/base"

module Modulr
  class Client
    include Modulr::API::Services

    SANDBOX_URL = "https://api-sandbox.modulrfinance.com/api-sandbox-token"

    attr_reader :base_url, :origin, :proxy, :username, :logger_enabled, :logger_middleware, :logger_options

    def initialize(options = {})
      @base_url = required_base_url(options)
      @origin = options[:origin] || default_origin
      @proxy = options[:proxy]
      @apikey = options[:apikey] || ENV["MODULR_APIKEY"]
      @apisecret = options[:apisecret] || ENV["MODULR_APISECRET"]
      @logger_enabled = options[:logger_enabled].nil? || options[:logger_enabled]
      @logger_middleware = options.fetch(:logger_middleware, Faraday::Response::Logger)
      @logger_options = options.fetch(:logger_options, {})
      @services = {}
    end

    private def required_base_url(options)
      base_url = options[:base_url]
      raise ArgumentError, "base_url is required, e.g. Modulr::Client::SANDBOX_URL" unless base_url

      base_url
    end

    # The default prints every instance variable, the API key and secret and the proxy credentials included.
    def inspect
      "#<#{self.class.name}>"
    end

    def connection
      @connection ||= Faraday.new do |builder|
        builder.use Faraday::Response::RaiseError
        builder.response :json,
                         content_type: /\bjson$/,
                         preserve_raw: true,
                         parser_options: { symbolize_names: true }
        builder.proxy = @proxy if proxy
        if @logger_enabled
          builder.use @logger_middleware, nil, { headers: false, bodies: false }.merge(@logger_options) do |logger|
            logger.filter(/("password":)"(\w+)"/, '\1[FILTERED]')
            logger.filter(/(Authorization: ).*$/, '\1[FILTERED]')
            logger.filter(/("secret":\s*)"[^"]*"/, '\1"[FILTERED]"')
          end
        end
        builder.adapter :net_http
      end
    end

    def get(path, options = {})
      request :get, path, nil, options
    end

    def post(path, data = nil, options = {})
      request :post, path, data, options
    end

    def put(path, data = nil, options = {})
      request :put, path, data, options
    end

    def self.idempotency_nonce(idempotency_key, apikey: ENV["MODULR_APIKEY"])
      digest = OpenSSL::Digest.new("SHA256")
      hash = OpenSSL::HMAC.digest(digest, apikey, idempotency_key)
      Base64.urlsafe_encode64(hash)
    end

    def request(method, path, data = nil, options = {})
      request_options = request_options(method, path, data, options)
      uri = "#{base_url}#{path}"

      begin
        connection.run_request(method, uri, request_options[:body], request_options[:headers]) do |request|
          merge_query_params(request, method, options)
        end
      rescue StandardError => e
        handle_request_error(e)
      end
    end

    alias execute request

    def request_options(method, _path, data, options)
      default_options.tap do |defaults|
        add_idempotency_headers!(defaults[:headers], method, options)
        add_auth_options!(defaults)

        defaults[:body] = JSON.dump(data) if data
      end
    end

    def add_auth_options!(options)
      return sandbox_auth_options(options[:headers]) if @base_url.eql?(SANDBOX_URL)

      auth_options(options[:headers])
    end

    def sandbox_auth_options(options)
      options[:authorization] = @apikey
    end

    def auth_options(options)
      nonce = options["x-mod-nonce"]
      signature = Auth::Signature.calculate(apikey: @apikey, apisecret: @apisecret, nonce: nonce)

      options[:authorization] = signature.authorization
      options[:date] = signature.timestamp
      options["x-mod-nonce"] = signature.nonce
    end

    private def add_idempotency_headers!(headers, method, options)
      return if method == :get

      idempotency_key = options.delete(:idempotency_key)
      return unless idempotency_key

      nonce = self.class.idempotency_nonce(idempotency_key, apikey: @apikey)
      headers["x-mod-nonce"] = nonce
      headers["x-mod-retry"] = "true"
    end

    private def merge_query_params(request, method, options)
      return unless options
      return unless method == :get

      request.params.update(options.except(:idempotency_key))
    end

    def handle_request_error(error)
      case error
      when Faraday::ClientError
        raise ClientError, error
      when Faraday::TimeoutError
        raise TimeoutError, error
      when Faraday::ServerError
        raise ServerError, error
      else
        raise Error, error
      end
    end

    def default_origin
      "Modulr/#{Modulr::VERSION} Ruby Client (Faraday/#{Faraday::VERSION})"
    end

    private def default_options
      {
        url: base_url,
        headers: {
          content_type: "application/json",
        },
      }
    end
  end
end
