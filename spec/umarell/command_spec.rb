# frozen_string_literal: true

require 'rbconfig'

describe Umarell::Command do
  it 'passes arguments literally, without shell expansion' do
    result = described_class.new('echo', ['a dir; echo $HOME `pwd`']).run

    expect(result.stdout).to eq("a dir; echo $HOME `pwd`\n")
  end

  it 'returns the exit status of the command' do
    expect(described_class.new(RbConfig.ruby, ['-e', 'exit 3']).run.status).to eq(3)
  end

  it 'captures output and status without printing' do
    command = described_class.new(RbConfig.ruby, ['-e', '$stdout.print "out"; $stderr.print "err"; exit 3'])
    result = nil

    expect { result = command.run }.not_to output.to_stdout_from_any_process
    expect(result).to eq(Umarell::Result.new(status: 3, stdout: 'out', stderr: 'err'))
  end

  it 'fails a command given more arguments than the system takes' do
    result = described_class.new('true', Array.new(40_000) { 'a' * 100 }).run

    expect(result.status).to eq(1)
    expect(result.stderr).to include('true', 'too many files')
  end

  it 'captures a command that is not installed' do
    result = described_class.new('umarell-missing-command').run

    expect(result).to eq(
      Umarell::Result.new(status: 127, stdout: '', stderr: "umarell: umarell-missing-command: command not found\n")
    )
  end
end
