# frozen_string_literal: true

require "test_helper"
require "open3"

module ProductTaxonomy
  class IdLedgerCheckTest < TestCase
    # A base or head with the given ledgers and data, as `{type => text}` and `{type => [[id, key], ...]}`.
    class Snapshot
      def initialize(ledgers, records)
        @ledgers = ledgers
        @records = records
      end

      def ledger(type)
        text = @ledgers.fetch(type) { return }
        IdLedger.parse(type, "id\tkey\tintroduced_in\n#{text}", source: "data/ids/#{type}.tsv")
      end

      def records(type) = @records.fetch(type, [])
    end

    EMPTY_LEDGERS = IdLedger::TYPES.to_h { [_1, ""] }.freeze

    test "passes when the ledger is unchanged and lists every record" do
      ledgers = EMPTY_LEDGERS.merge("values" => "1\tcolor__black\t2024-07\n2\tcolor__red\t2024-07\n")
      records = { "values" => [[1, "color__black"]] }

      assert_empty errors(base: [ledgers, records], head: [ledgers, records])
    end

    test "rule a: every record in the head data needs a line with its key" do
      ledgers = EMPTY_LEDGERS.merge("values" => "1\tcolor__black\t2024-07\n")

      assert_equal(
        ["data/ids/values.tsv has no line for value 2 (`color__blue`). Run `bin/product_taxonomy sync_id_ledger` in " \
          "dev/ to add it."],
        errors(base: [ledgers, {}], head: [ledgers, { "values" => [[1, "color__black"], [2, "color__blue"]] }]),
      )
      assert_match(
        /\AValue 1 is `color__ink` in the data but `color__black` in data/,
        errors(base: [ledgers, {}], head: [ledgers, { "values" => [[1, "color__ink"]] }]).sole,
      )
    end

    test "rule b: no line is removed, even when its record is" do
      base = EMPTY_LEDGERS.merge("values" => "1\tcolor__black\t2024-07\n2\tcolor__red\t2024-07\n")
      head = EMPTY_LEDGERS.merge("values" => "1\tcolor__black\t2024-07\n")

      assert_match(
        /\Adata\/ids\/values.tsv lost the line "2\\tcolor__red\\t2024-07"/,
        errors(base: [base, { "values" => [[2, "color__red"]] }], head: [head, {}]).sole,
      )
    end

    test "rule c: the line of a removed record never changes" do
      base = EMPTY_LEDGERS.merge("values" => "1\tcolor__black\t2024-07\n")

      [
        "1\tcolor__new_meaning\t2024-07\n",
        "1\tcolor__black\t2026-10\n",
      ].each do |head_line|
        head = EMPTY_LEDGERS.merge("values" => head_line)

        assert_equal 1, errors(base: [base, {}], head: [head, {}]).size, head_line.inspect
      end
    end

    test "rule c: a renamed record updates its key, but a removed ID cannot come back with a new key" do
      base = EMPTY_LEDGERS.merge("values" => "1\tcolor__black\t2024-07\n")
      head = EMPTY_LEDGERS.merge("values" => "1\tcolor__ink\t2024-07\n")
      renamed = { "values" => [[1, "color__ink"]] }

      assert_empty errors(base: [base, { "values" => [[1, "color__black"]] }], head: [head, renamed])
      assert_match(
        /\AValue 1 was `color__black` before it was removed, and is back as `color__ink`/,
        errors(base: [base, {}], head: [head, renamed]).sole,
      )
      assert_empty errors(base: [base, {}], head: [base, { "values" => [[1, "color__black"]] }])
    end

    test "rule d: a new integer ID must be above every ID in the base ledger" do
      base = EMPTY_LEDGERS.merge("values" => "1\tcolor__black\t2024-07\n5\tcolor__red\t2024-07\n")

      assert_empty errors(base: [base, {}], head: [add_line(base, "values", "6\tcolor__blue"), {}])
      assert_match(
        /\AValue 3 \(`color__blue`\) is new, but data\/ids\/values.tsv already goes up to 5\. .* new IDs start at 6/,
        errors(base: [base, {}], head: [add_line(base, "values", "3\tcolor__blue"), {}]).sole,
      )
    end

    test "rule d: a new category ID must be above the IDs of its parent's children in the base ledger" do
      base = EMPTY_LEDGERS.merge("categories" => "aa\tA\t2024-07\naa-1\tA 1\t2024-07\naa-3\tA 3\t2024-07\n")

      assert_empty errors(base: [base, {}], head: [add_line(base, "categories", "aa-4\tA 4"), {}])
      assert_empty errors(base: [base, {}], head: [add_line(base, "categories", "aa-1-1\tA 1 1"), {}])
      assert_empty errors(base: [base, {}], head: [add_line(base, "categories", "ab\tB"), {}])
      assert_match(
        /\ACategory aa-2 \(`A 2`\) is new, but aa already had a child aa-3\./,
        errors(base: [base, {}], head: [add_line(base, "categories", "aa-2\tA 2"), {}]).sole,
      )
    end

    test "only checks rule a when the base has no ledger" do
      head = EMPTY_LEDGERS.merge("values" => "3\tcolor__blue\t2024-07\n")
      check = IdLedgerCheck.new(base: Snapshot.new({}, {}), head: Snapshot.new(head, { "values" => [[3, "color__blue"]] }))

      assert_empty check.errors
      assert_equal 5, check.notes.size
      assert_equal "The base has no data/ids/values.tsv yet, so only checked that every value has its line.",
        check.notes.first
    end

    test "reports a malformed ledger" do
      head = EMPTY_LEDGERS.merge("values" => "1\tcolor__black\n")

      assert_equal(
        ["data/ids/values.tsv:2: expected `id<TAB>key<TAB>introduced_in`, got \"1\\tcolor__black\""],
        errors(base: [EMPTY_LEDGERS, {}], head: [head, {}]),
      )
    end

    test "reads the base from git and the head from the working tree" do
      Dir.mktmpdir do |repo|
        write_data(repo, ledger: "1\tcolor__black\t2024-07\n2\tcolor__red\t2024-07\n", values: [[1, "color__black"]])
        git(repo, "add", ".")
        git(repo, "commit", "--quiet", "--message", "Base")
        write_data(repo, ledger: "1\tcolor__black\t2024-07\n", values: [[1, "color__black"]])

        base = IdLedgerCheck::Revision.new("HEAD", repo_root: repo)
        check = IdLedgerCheck.new(base:, head: IdLedgerCheck::WorkingTree.new(File.join(repo, "data")))

        assert_equal git(repo, "rev-parse", "HEAD").strip, base.sha
        assert_equal [[1, "color__black"]], base.records("values")
        assert_equal ["aa", "Apparel & Accessories"], base.records("categories").sole
        assert_match(/lost the line "2\\tcolor__red\\t2024-07"/, check.errors.sole)

        git(repo, "rm", "-r", "--quiet", "--force", "data/ids")
        git(repo, "commit", "--quiet", "--message", "No ledger")

        assert_nil IdLedgerCheck::Revision.new("HEAD", repo_root: repo).ledger("values")
      end
    end

    test "Revision explains how to fix a base that cannot be read" do
      Dir.mktmpdir do |repo|
        git(repo, "init", "--quiet")

        error = assert_raises(ArgumentError) { IdLedgerCheck::Revision.new("HEAD^1", repo_root: repo) }

        assert_match(/\ACannot read the base revision HEAD\^1\. Pass one with --base, or fetch more history/, error.message)
      end
    end

    private

    def errors(base:, head:)
      IdLedgerCheck.new(base: Snapshot.new(*base), head: Snapshot.new(*head)).errors
    end

    def add_line(ledgers, type, line) = ledgers.merge(type => "#{ledgers[type]}#{line}\t2027-01-unstable\n")

    def write_data(repo, ledger:, values:)
      data = File.join(repo, "data")
      FileUtils.mkdir_p([File.join(data, "ids"), File.join(data, "categories")])
      File.write(File.join(data, "values.yml"), values.map { |id, key| "- id: #{id}\n  friendly_id: #{key}\n" }.join)
      File.write(File.join(data, "attributes.yml"), "base_attributes: []\n")
      File.write(File.join(data, "return_reasons.yml"), "[]\n")
      File.write(File.join(data, "disclosures.yml"), "[]\n")
      File.write(File.join(data, "categories", "aa.yml"), "- id: aa\n  name: Apparel & Accessories\n")
      IdLedger::TYPES.each do |type|
        text = type == "values" ? ledger : (type == "categories" ? "aa\tApparel & Accessories\t2024-07\n" : "")
        File.write(File.join(data, "ids", "#{type}.tsv"), "id\tkey\tintroduced_in\n#{text}")
      end
    end

    def git(repo, *args)
      git_env = { "GIT_CONFIG_GLOBAL" => File::NULL, "GIT_CONFIG_NOSYSTEM" => "1" }
      identity = ["-c", "user.name=Test", "-c", "user.email=test@example.com", "-c", "commit.gpgsign=false"]
      git(repo, "init", "--quiet") unless args.first == "init" || File.exist?(File.join(repo, ".git"))
      stdout, stderr, status = Open3.capture3(git_env, "git", *identity, *args, chdir: repo)
      raise "git #{args.join(" ")} failed: #{stderr}" unless status.success?

      stdout
    end
  end
end
