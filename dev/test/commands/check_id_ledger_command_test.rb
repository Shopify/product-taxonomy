# frozen_string_literal: true

require "test_helper"

module ProductTaxonomy
  class CheckIdLedgerCommandTest < TestCase
    setup do
      IdLedgerCheck::Revision.stubs(:new).returns(stub(sha: "0123456789abcdef"))
      IdLedgerCheck.any_instance.stubs(:notes).returns([])
    end

    test "execute compares with HEAD^1 by default, which is the base branch in CI" do
      IdLedgerCheck::Revision.expects(:new).with("HEAD^1", repo_root: File.expand_path("..", ProductTaxonomy.data_path))
        .returns(stub(sha: "0123456789abcdef"))
      IdLedgerCheck.any_instance.stubs(:errors).returns([])

      CheckIdLedgerCommand.new(quiet: true).execute
    end

    test "execute raises when the check finds problems" do
      IdLedgerCheck.any_instance.stubs(:errors).returns(["First problem", "Second problem"])

      error = assert_raises(RuntimeError) { CheckIdLedgerCommand.new(base: "origin/main", quiet: true).execute }

      assert_equal "The ID ledger check found 2 problem(s), listed above.", error.message
    end
  end
end
