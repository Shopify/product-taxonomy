# frozen_string_literal: true

require "thor"
require_relative "commands/command"
require_relative "commands/generate_dist_command"
require_relative "commands/find_unmapped_external_categories_command"
require_relative "commands/generate_docs_command"
require_relative "commands/generate_release_command"
require_relative "commands/stage_dist_assets_command"
require_relative "commands/publish_release_assets_command"
require_relative "commands/backfill_release_assets_command"
require_relative "commands/dump_categories_command"
require_relative "commands/dump_attributes_command"
require_relative "commands/dump_values_command"
require_relative "commands/dump_integration_full_names_command"
require_relative "commands/sync_en_localizations_command"
require_relative "commands/add_category_command"
require_relative "commands/add_attribute_command"
require_relative "commands/add_attributes_to_categories_command"
require_relative "commands/add_value_command"
require_relative "commands/dump_return_reasons_command"
require_relative "commands/dump_disclosures_command"
require_relative "commands/add_return_reason_command"
require_relative "commands/add_return_reasons_to_categories_command"
require_relative "commands/sync_id_ledger_command"
require_relative "commands/check_id_ledger_command"

module ProductTaxonomy
  class Cli < Thor
    class << self
      def exit_on_failure? = true
    end

    class_option :quiet,
      type: :boolean,
      default: false,
      aliases: ["q"],
      desc: "Suppress informational messages, only output errors"
    class_option :verbose,
      type: :boolean,
      default: false,
      aliases: ["v"],
      desc: "Enable verbose output"

    desc "dist", "Generate the taxonomy distribution"
    option :version, type: :string, desc: "The version of the taxonomy to generate"
    option :locales, type: :array, default: ["en"], desc: "The locales to generate"
    def dist
      GenerateDistCommand.new(options).run
    end

    desc "unmapped_external_categories",
      "Find categories in an external taxonomy that are not mapped from the Shopify taxonomy"
    option :external_taxonomy, type: :string, desc: "The external taxonomy to find unmapped categories in"
    def unmapped_external_categories(name_and_version)
      FindUnmappedExternalCategoriesCommand.new(options).run(name_and_version)
    end

    desc "docs", "Generate documentation files"
    option :version, type: :string, desc: "The version of the documentation to generate"
    def docs
      GenerateDocsCommand.new(options).run
    end

    desc "release CURRENT_VERSION NEXT_VERSION", "Generate a release for CURRENT_VERSION and move to NEXT_VERSION (must end with '-unstable')"
    option :locales, type: :array, default: ["all"], desc: "The locales to generate"
    def release(current_version, next_version)
      GenerateReleaseCommand.new(options.merge(current_version:, next_version:)).run
    end

    desc "stage_dist_assets", "Flatten and gzip distribution files using release asset names"
    option :input_path, type: :string, required: true, desc: "Distribution directory to stage"
    option :output_path, type: :string, required: true, desc: "Directory to replace with staged assets; existing contents will be deleted"
    def stage_dist_assets
      StageDistAssetsCommand.new(options).run
    end

    desc "publish_release_assets TAG", "Generate, upload, and verify assets for a stable release tag"
    def publish_release_assets(tag)
      PublishReleaseAssetsCommand.new(options.merge(tag:)).run
    end

    desc "backfill_release_assets", "Publish historical dist files for existing stable releases"
    option :tags, type: :array, desc: "Stable release tags to backfill; defaults to all stable GitHub releases"
    option :dry_run, type: :boolean, default: false, desc: "Resolve and stage historical files without uploading"
    def backfill_release_assets
      BackfillReleaseAssetsCommand.new(options).run
    end

    desc "dump_categories", "Dump category verticals to YAML files"
    option :verticals, type: :array, desc: "List of vertical IDs to dump (defaults to all verticals)"
    def dump_categories
      DumpCategoriesCommand.new(options).run
    end

    desc "dump_attributes", "Dump attributes to YAML file"
    def dump_attributes
      DumpAttributesCommand.new(options).run
    end

    desc "dump_values", "Dump values to YAML file"
    def dump_values
      DumpValuesCommand.new(options).run
    end

    desc "dump_integration_full_names", "Dump `full_names.yml` from current taxonomy for integrations"
    option :version, type: :string, desc: "Version with which to label the dumped data"
    def dump_integration_full_names
      DumpIntegrationFullNamesCommand.new(options).run
    end

    desc "sync_en_localizations", "Sync English localizations for categories, attributes, and values"
    option :targets, type: :string, desc: "List of targets to sync. Valid targets are: categories, attributes, values"
    def sync_en_localizations
      SyncEnLocalizationsCommand.new(options).run
    end

    desc "add_category NAME PARENT_ID", "Add a new category to the taxonomy with NAME, as a child of PARENT_ID"
    option :id, type: :string, desc: "Override the created category's ID"
    option :inherits_return_reasons,
      type: :boolean,
      default: true,
      desc: "Whether the created category inherits its ancestors' return reasons (default: true)"
    def add_category(name, parent_id)
      AddCategoryCommand.new(options.merge(name:, parent_id:)).run
    end

    desc "add_attribute NAME DESCRIPTION", "Add a new attribute to the taxonomy with NAME and DESCRIPTION"
    option :values, type: :string, desc: "A comma separated list of values to add to the attribute"
    option :base_attribute_friendly_id, type: :string, desc: "Create an extended attribute by extending the attribute with this friendly ID"
    def add_attribute(name, description)
      AddAttributeCommand.new(options.merge(name:, description:)).run
    end

    desc "add_attributes_to_categories ATTRIBUTE_FRIENDLY_IDS CATEGORY_IDS",
      "Add one or more attributes to one or more categories. ATTRIBUTE_FRIENDLY_IDS is a comma-separated list of attribute friendly IDs."
    option :include_descendants, type: :boolean, desc: "When set, the attributes will be added to all descendants of the specified categories"
    def add_attributes_to_categories(attribute_friendly_ids, category_ids)
      AddAttributesToCategoriesCommand.new(options.merge(attribute_friendly_ids:, category_ids:)).run
    end

    desc "add_value NAME ATTRIBUTE_FRIENDLY_ID", "Add a new value with NAME to the primary attribute with ATTRIBUTE_FRIENDLY_ID"
    def add_value(name, attribute_friendly_id)
      AddValueCommand.new(options.merge(name:, attribute_friendly_id:)).run
    end

    desc "add_return_reason NAME DESCRIPTION", "Add a new return reason to the taxonomy with NAME and DESCRIPTION"
    def add_return_reason(name, description)
      AddReturnReasonCommand.new(options.merge(name:, description:)).run
    end

    desc "dump_return_reasons", "Dump return reasons to YAML file"
    def dump_return_reasons
      DumpReturnReasonsCommand.new(options).run
    end

    desc "dump_disclosures", "Dump disclosures to YAML file"
    def dump_disclosures
      DumpDisclosuresCommand.new(options).run
    end

    desc "sync_id_ledger", "Add new records to the ID ledger in data/ids/, and update the keys of renamed records"
    def sync_id_ledger
      SyncIdLedgerCommand.new(options).run
    end

    desc "check_id_ledger", "Check that no ID in data/ids/ was removed or given a new meaning since a base revision"
    option :base, type: :string, default: "HEAD^1", desc: "The revision to compare with"
    def check_id_ledger
      CheckIdLedgerCommand.new(options).run
    end

    desc "add_return_reasons_to_categories RETURN_REASON_FRIENDLY_IDS CATEGORY_IDS",
      "Add one or more return reasons to one or more categories. RETURN_REASON_FRIENDLY_IDS is a comma-separated list of return reason friendly IDs."
    option :include_descendants, type: :boolean, desc: "When set, the return reasons will be added to all descendants of the specified categories"
    def add_return_reasons_to_categories(return_reason_friendly_ids, category_ids)
      AddReturnReasonsToCategoriesCommand.new(options.merge(return_reason_friendly_ids:, category_ids:)).run
    end
  end
end
