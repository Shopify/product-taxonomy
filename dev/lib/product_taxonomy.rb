# frozen_string_literal: true

require "active_support/all"
require "active_model"

module ProductTaxonomy
  DEFAULT_DATA_PATH = File.expand_path("../../data", __dir__)

  class << self
    attr_writer :data_path

    def data_path
      @data_path ||= DEFAULT_DATA_PATH
    end
  end
end

require_relative "product_taxonomy/version"
require_relative "product_taxonomy/loader"
require_relative "product_taxonomy/alphanumeric_sorter"
require_relative "product_taxonomy/identifier_formatter"
require_relative "product_taxonomy/id_ledger"
require_relative "product_taxonomy/id_ledger_check"
require_relative "product_taxonomy/localizations_validator"
require_relative "product_taxonomy/command_executor"
require_relative "product_taxonomy/tagged_release_workspace"
require_relative "product_taxonomy/release_asset_publisher"
require_relative "product_taxonomy/dist_asset_stager"
require_relative "product_taxonomy/changelog_generator"
require_relative "product_taxonomy/models/mixins/localized"
require_relative "product_taxonomy/models/mixins/indexed"
require_relative "product_taxonomy/models/mixins/formatted_validation_errors"
require_relative "product_taxonomy/models/attribute"
require_relative "product_taxonomy/models/extended_attribute"
require_relative "product_taxonomy/models/value"
require_relative "product_taxonomy/models/return_reason"
require_relative "product_taxonomy/models/disclosure"
require_relative "product_taxonomy/models/category"
require_relative "product_taxonomy/models/taxonomy"
require_relative "product_taxonomy/models/mapping_rule"
require_relative "product_taxonomy/models/integration_version"
require_relative "product_taxonomy/models/serializers/category/data/data_serializer"
require_relative "product_taxonomy/models/serializers/category/data/localizations_serializer"
require_relative "product_taxonomy/models/serializers/category/data/full_names_serializer"
require_relative "product_taxonomy/models/serializers/category/docs/siblings_serializer"
require_relative "product_taxonomy/models/serializers/category/docs/search_serializer"
require_relative "product_taxonomy/models/serializers/category/dist/json_serializer"
require_relative "product_taxonomy/models/serializers/category/dist/txt_serializer"
require_relative "product_taxonomy/models/serializers/attribute/data/data_serializer"
require_relative "product_taxonomy/models/serializers/attribute/data/localizations_serializer"
require_relative "product_taxonomy/models/serializers/attribute/docs/base_and_extended_serializer"
require_relative "product_taxonomy/models/serializers/attribute/docs/reversed_serializer"
require_relative "product_taxonomy/models/serializers/attribute/docs/search_serializer"
require_relative "product_taxonomy/models/serializers/attribute/dist/json_serializer"
require_relative "product_taxonomy/models/serializers/attribute/dist/txt_serializer"
require_relative "product_taxonomy/models/serializers/value/data/data_serializer"
require_relative "product_taxonomy/models/serializers/value/data/localizations_serializer"
require_relative "product_taxonomy/models/serializers/value/docs/reversed_serializer"
require_relative "product_taxonomy/models/serializers/value/docs/search_serializer"
require_relative "product_taxonomy/models/serializers/value/dist/json_serializer"
require_relative "product_taxonomy/models/serializers/value/dist/txt_serializer"
require_relative "product_taxonomy/models/serializers/return_reason/data/data_serializer"
require_relative "product_taxonomy/models/serializers/return_reason/data/localizations_serializer"
require_relative "product_taxonomy/models/serializers/return_reason/docs/base_serializer"
require_relative "product_taxonomy/models/serializers/return_reason/docs/reversed_serializer"
require_relative "product_taxonomy/models/serializers/return_reason/docs/search_serializer"
require_relative "product_taxonomy/models/serializers/return_reason/dist/json_serializer"
require_relative "product_taxonomy/models/serializers/return_reason/dist/txt_serializer"
require_relative "product_taxonomy/models/serializers/disclosure/data/data_serializer"
require_relative "product_taxonomy/models/serializers/disclosure/data/localizations_serializer"
require_relative "product_taxonomy/models/serializers/disclosure/docs/yaml_serializer"
require_relative "product_taxonomy/models/serializers/disclosure/docs/search_serializer"
require_relative "product_taxonomy/models/serializers/disclosure/dist/json_serializer"
require_relative "product_taxonomy/models/serializers/disclosure/dist/txt_serializer"
