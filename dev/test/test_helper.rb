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
      # Give each test an empty ID ledger, so that no test reads or changes the one in data/ids/, and a fixed version.
      @id_ledger_directory = Dir.mktmpdir
      IdLedger.stubs(:directory).returns(@id_ledger_directory)
      IdLedger.stubs(:current_version).returns("2027-01-unstable")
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

    # Write a ledger file, given its lines, to the test's own ID ledger directory.
    def write_id_ledger(type, lines)
      File.write(IdLedger.path(type), "#{IdLedger::HEADER}\n#{lines}")
    end
  end
end
