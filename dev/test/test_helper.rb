# frozen_string_literal: true

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))

require "product_taxonomy"
require "product_taxonomy/cli"
require "active_support/testing/autorun"
require "minitest/benchmark"
require "minitest/pride"
require "minitest/hooks/default"
require "mocha/minitest"
require "tmpdir"

module ProductTaxonomy
  class TestCase < ActiveSupport::TestCase
    setup do
      # Give each test an empty ID ledger, so that no test reads or changes the one in data/ids/.
      @id_ledger_directory = Dir.mktmpdir
      IdLedger.stubs(:directory).returns(@id_ledger_directory)
    end

    teardown do
      ProductTaxonomy::Value.reset
      ProductTaxonomy::Attribute.reset
      ProductTaxonomy::Category.reset
      ProductTaxonomy::ReturnReason.reset
      ProductTaxonomy::Disclosure.reset
      ProductTaxonomy.data_path = nil
      FileUtils.remove_entry(@id_ledger_directory)
    end
  end
end
