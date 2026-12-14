# frozen_string_literal: true

require "test_helper"

module ProductTaxonomy
  class SyncIdLedgerCommandTest < TestCase
    test "execute adds missing records, updates renamed ones and writes only the ledgers that changed" do
      write_id_ledger("values", "1\tcolor__black\t2024-07\n2\tcolor__navy\t2024-07\n3\tcolor__removed\t2024-07\n")
      IdLedger.stubs(:records_in_data).returns([])
      IdLedger.stubs(:records_in_data).with("values").returns([[1, "color__black"], [2, "color__dark_blue"], [4, "color__gold"]])

      SyncIdLedgerCommand.new(quiet: true).execute

      assert_equal "id\tkey\tintroduced_in\n1\tcolor__black\t2024-07\n2\tcolor__dark_blue\t2024-07\n" \
        "3\tcolor__removed\t2024-07\n4\tcolor__gold\t2027-01-unstable\n", File.read(IdLedger.path("values"))
      assert_equal ["values.tsv"], Dir.children(IdLedger.directory)
    end
  end
end
