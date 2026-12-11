# frozen_string_literal: true

require "test_helper"

module ProductTaxonomy
  class IdLedgerTest < TestCase
    test "parse reads every line, and to_tsv writes the same text back" do
      text = "id\tkey\tintroduced_in\n1\tcolor__black\t2024-07\n2\tcolor__blue\t2027-01-unstable\n"

      ledger = IdLedger.parse("values", text, source: "values.tsv")

      assert_equal [1, 2], ledger.ids
      assert_equal IdLedger::Line.new(2, "color__blue", "2027-01-unstable"), ledger[2]
      assert_equal text, ledger.to_tsv
    end

    test "to_tsv sorts integer IDs numerically" do
      ledger = IdLedger.new("attributes")
      [10, 9, 100].each { |id| ledger.add(id, "attribute_#{id}", "2024-07") }

      assert_equal ["id", "9", "10", "100"], ledger.to_tsv.lines.map { _1.split("\t").first.chomp }
    end

    test "to_tsv sorts category IDs segment by segment" do
      ledger = IdLedger.new("categories")
      ["ab", "aa-1-10", "aa-2", "aa-1-9", "aa", "aa-1", "aa-1-9-1"].each { |id| ledger.add(id, "Category #{id}", "2024-07") }

      assert_equal(
        ["id", "aa", "aa-1", "aa-1-9", "aa-1-9-1", "aa-1-10", "aa-2", "ab"],
        ledger.to_tsv.lines.map { _1.split("\t").first.chomp },
      )
    end

    test "parse rejects a file that does not start with the header" do
      error = assert_raises(IdLedger::ParseError) { IdLedger.parse("values", "1\tcolor__black\t2024-07\n", source: "x") }

      assert_equal "x: the first line must be \"id\\tkey\\tintroduced_in\"", error.message
    end

    test "parse rejects a file that does not end with a line break" do
      text = "id\tkey\tintroduced_in\n1\tcolor__black\t2024-07"

      error = assert_raises(IdLedger::ParseError) { IdLedger.parse("values", text, source: "x") }

      assert_equal "x: the file must end with a line break", error.message
    end

    test "parse rejects malformed lines" do
      [
        ["values", "1\tcolor__black"],
        ["values", "1\tcolor__black\t2024-07\textra"],
        ["values", "0\tcolor__black\t2024-07"],
        ["values", "01\tcolor__black\t2024-07"],
        ["values", "aa\tcolor__black\t2024-07"],
        ["values", "1\t\t2024-07"],
        ["values", "1\tcolor__black\t2024 07"],
        ["values", "1\tcolor__black\t2024-07\r"],
        ["categories", "AA-1\tClothing\t2024-07"],
        ["categories", "aa-x\tClothing\t2024-07"],
      ].each do |type, row|
        error = assert_raises(IdLedger::ParseError, row.inspect) do
          IdLedger.parse(type, "id\tkey\tintroduced_in\n#{row}\n", source: "x")
        end
        assert_equal "x:2: expected `id<TAB>key<TAB>introduced_in`, got #{row.inspect}", error.message
      end
    end

    test "parse rejects an ID that is listed twice" do
      text = "id\tkey\tintroduced_in\n1\tcolor__black\t2024-07\n1\tcolor__blue\t2024-07\n"

      error = assert_raises(IdLedger::ParseError) { IdLedger.parse("values", text, source: "x") }

      assert_equal "x:3: ID 1 is listed twice", error.message
    end

    test "add rejects an ID that is already in the ledger" do
      ledger = IdLedger.new("values")
      ledger.add(1, "color__black", "2024-07")

      error = assert_raises(ArgumentError) { ledger.add(1, "color__blue", "2027-01-unstable") }

      assert_equal "values ID 1 is already in the ID ledger", error.message
    end

    test "add rejects keys that cannot be stored in a TSV file" do
      ledger = IdLedger.new("categories")

      ["Tab\tName", "Line\nBreak", "Carriage\rReturn", "", nil].each do |key|
        assert_raises(ArgumentError, key.inspect) { ledger.add("aa", key, "2024-07") }
      end
      assert_equal 0, ledger.size
    end

    test "new rejects unknown types" do
      assert_raises(ArgumentError) { IdLedger.new("value") }
    end

    test "write writes the sorted ledger to the type's file" do
      ledger = IdLedger.new("return_reasons")
      ledger.add(2, "changed_my_mind", "2026-02")
      ledger.add(1, "unknown", "2026-02")

      ledger.write

      assert_equal File.join(IdLedger.directory, "return_reasons.tsv"), IdLedger.path("return_reasons")
      assert_equal ledger.to_tsv, File.read(IdLedger.path("return_reasons"))
      assert_equal "1\tunknown\t2026-02\n", File.readlines(IdLedger.path("return_reasons"))[1]
    end
  end
end
