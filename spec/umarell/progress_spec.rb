# frozen_string_literal: true

require 'stringio'

describe Umarell::Progress do
  # A terminal 50 columns wide that keeps what is written to it
  let(:terminal) do
    Class.new(StringIO) do
      def tty? = true
      def winsize = [24, 50]
    end.new
  end

  it 'names the tools it is waiting for under what the run prints' do
    progress = described_class.for(%w[reek rubocop], terminal, {})

    progress.above { terminal.puts 'Running 2 tools' }

    expect(terminal.string).to eq("\r\e[2KRunning 2 tools\nwaiting for reek, rubocop")
  end

  it 'redraws the line without a tool that is done' do
    progress = described_class.for(%w[reek rubocop], terminal, {})

    progress.done('reek')

    expect(terminal.string).to eq("\r\e[2Kwaiting for rubocop")
  end

  it 'leaves an empty line when every tool is done' do
    progress = described_class.for(%w[reek], terminal, {})
    progress.above { nil }

    progress.done('reek')

    expect(terminal.string).to end_with("waiting for reek\r\e[2K")
  end

  it 'cuts the line before the last column of the terminal' do
    progress = described_class.for(%w[bundler-audit brakeman rubocop erb_lint reek], terminal, {})

    progress.above { nil }

    expect(terminal.string).to eq("\r\e[2Kwaiting for bundler-audit, brakeman, rubocop, er…")
  end

  it 'adds what a tool says about its progress' do
    progress = described_class.for(%w[mutations], terminal, {})

    progress.note('mutations', '1 of 4 changes tried')
    progress.note('mutations', '2 of 4 changes tried')

    expect(terminal.string).to end_with("\r\e[2Kwaiting for mutations, 2 of 4 changes tried")
  end

  it 'takes a note without drawing in a pipe' do
    pipe = StringIO.new

    described_class.for(%w[mutations], pipe, {}).note('mutations', 'x')

    expect(pipe.string).to eq('')
  end

  it 'draws nothing into a pipe' do
    pipe = StringIO.new
    progress = described_class.for(%w[reek], pipe, {})

    progress.above { pipe.puts 'reek: passed' }
    progress.done('reek')

    expect(pipe.string).to eq("reek: passed\n")
  end

  it 'draws nothing on a dumb terminal' do
    progress = described_class.for(%w[reek], terminal, { 'TERM' => 'dumb' })

    progress.above { terminal.puts 'reek: passed' }

    expect(terminal.string).to eq("reek: passed\n")
  end
end
