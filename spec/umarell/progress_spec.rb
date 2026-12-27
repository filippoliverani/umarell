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

    expect(terminal.string).to eq("\r\e[2KRunning 2 tools\n~~~~~~~ [Umarell] waiting for reek, rubocop")
  end

  it 'redraws the line without a tool that is done' do
    progress = described_class.for(%w[reek rubocop], terminal, {})

    progress.done('reek')

    expect(terminal.string).to eq("\r\e[2K~~~~~~~ [Umarell] waiting for rubocop")
  end

  it 'leaves an empty line when every tool is done' do
    progress = described_class.for(%w[reek], terminal, {})
    progress.above { nil }

    progress.done('reek')

    expect(terminal.string).to end_with("waiting for reek\r\e[2K")
  end

  it 'cuts the line before the last column of the terminal' do
    progress = described_class.for(%w[bundler-audit brakeman rubocop], terminal, {})

    progress.above { nil }

    expect(terminal.string).to eq("\r\e[2K~~~~~~~ [Umarell] waiting for bundler-audit, bra…")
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
