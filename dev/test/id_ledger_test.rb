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

    test "load reads the type's file, and an empty ledger when there is none" do
      assert_equal 0, IdLedger.load("values").size

      File.write(IdLedger.path("values"), "id\tkey\tintroduced_in\n7\tcolor__red\t2024-07\n")

      assert_equal IdLedger::Line.new(7, "color__red", "2024-07"), IdLedger.load("values")[7]
    end

    test "current_version reads the VERSION file next to the data" do
      IdLedger.unstub(:current_version)

      assert_equal File.read(File.expand_path("../VERSION", ProductTaxonomy.data_path)).strip, IdLedger.current_version
    end

    test "records_in_data reads the ID and key of every record of a type" do
      data_path = Dir.mktmpdir
      FileUtils.mkdir_p(File.join(data_path, "categories"))
      File.write(File.join(data_path, "values.yml"), "- id: 2\n  name: Blue\n  friendly_id: color__blue\n")
      File.write(File.join(data_path, "attributes.yml"), "base_attributes:\n- id: 1\n  friendly_id: color\n" \
        "extended_attributes:\n- friendly_id: shoe_color\n")
      File.write(File.join(data_path, "categories", "ab.yml"), "- id: ab\n  name: B\n  children: [ab-1]\n")
      File.write(File.join(data_path, "categories", "aa.yml"), "- id: aa\n  name: A\n- id: aa-1\n  name: A 1\n")
      File.write(File.join(data_path, "disclosures.yml"), "- id: 3\n  public_id: choking_hazard\n")

      assert_equal [[2, "color__blue"]], IdLedger.records_in_data("values", data_path:)
      assert_equal [[1, "color"]], IdLedger.records_in_data("attributes", data_path:)
      assert_equal [["aa", "A"], ["aa-1", "A 1"], ["ab", "B"]], IdLedger.records_in_data("categories", data_path:)
      assert_equal [[3, "choking_hazard"]], IdLedger.records_in_data("disclosures", data_path:)
    ensure
      FileUtils.remove_entry(data_path)
    end

    test "next_id is above every ID in the ledger and in the data" do
      ledger = ledger_with("values", [1, 2, 9])

      assert_equal 10, ledger.next_id([1, 2])
      assert_equal 13, ledger.next_id([1, 12])
      assert_equal 1, IdLedger.new("values").next_id([])
    end

    test "next_child_id is above every child of the parent in the ledger and in the data" do
      ledger = ledger_with("categories", ["aa", "aa-1", "aa-1-1", "aa-1-5", "aa-1-5-9", "aa-2"])

      assert_equal "aa-1-6", ledger.next_child_id("aa-1", ["aa-1-1"])
      assert_equal "aa-1-8", ledger.next_child_id("aa-1", ["aa-1-1", "aa-1-7"])
      assert_equal "aa-3", ledger.next_child_id("aa", ["aa-1"])
      assert_equal "aa-2-1", ledger.next_child_id("aa-2", [])
    end

    test "assignable? accepts only IDs above the ledger's, or above the parent's children for categories" do
      values = ledger_with("values", [1, 5])
      categories = ledger_with("categories", ["aa", "aa-1", "aa-1-1", "aa-1-4"])

      assert values.assignable?(6)
      assert_not values.assignable?(5)
      assert_not values.assignable?(3)
      assert categories.assignable?("aa-1-5")
      assert_not categories.assignable?("aa-1-2")
      assert categories.assignable?("aa-2")
      assert categories.assignable?("aa-1-4-1")
      assert categories.assignable?("ab")
      assert_not categories.assignable?("aa")
    end

    test "sync adds missing records, updates renamed ones and leaves the lines of removed IDs alone" do
      ledger = IdLedger.parse("values", "id\tkey\tintroduced_in\n1\tcolor__black\t2024-07\n2\tcolor__red\t2024-07\n" \
        "3\tcolor__navy\t2024-10\n", source: "x")

      added, renamed = ledger.sync([[1, "color__black"], [3, "color__dark_blue"], [4, "color__gold"]], "2027-01-unstable")

      assert_equal [1, 1], [added, renamed]
      assert_equal "id\tkey\tintroduced_in\n1\tcolor__black\t2024-07\n2\tcolor__red\t2024-07\n" \
        "3\tcolor__dark_blue\t2024-10\n4\tcolor__gold\t2027-01-unstable\n", ledger.to_tsv
    end

    test "the allocators of every record type take IDs above the ledger's" do
      { Value => "values", Attribute => "attributes", ReturnReason => "return_reasons", Disclosure => "disclosures" }
        .each { |model, type| assert_equal 8, model.next_id(ledger_with(type, [7])), model.name }

      write_id_ledger("categories", "aa\tA\t2024-07\naa-3\tA 3\t2024-07\n")

      assert_equal "aa-4", Category.new(id: "aa", name: "A").next_child_id
    end
    private

    def ledger_with(type, ids)
      IdLedger.new(type).tap { |ledger| ids.each { ledger.add(_1, "record_#{_1}", "2024-07") } }
    end
  end
end
