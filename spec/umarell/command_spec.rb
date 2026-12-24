# frozen_string_literal: true

require 'rbconfig'

describe Umarell::Command do
  it 'runs the command between a header and a footer' do
    command = described_class.new('echo', ['-opt', 'a_target'])

    expect { command.run }.to output(
      /\[Umarell\] Running echo.*^-opt a_target$.*\[Umarell\] echo run complete/m
    ).to_stdout_from_any_process
  end

  it 'passes arguments literally, without shell expansion' do
    command = described_class.new('echo', ['a dir; echo $HOME `pwd`'])

    expect { command.run }
      .to output(/^a dir; echo \$HOME `pwd`$/).to_stdout_from_any_process
  end

  it 'reports a command that is not installed' do
    command = described_class.new('umarell-missing-command')
    status = nil

    expect { status = command.run.status }
      .to output(/umarell-missing-command: command not found/).to_stdout_from_any_process
    expect(status).to eq(127)
  end

  it 'returns the exit status of the command' do
    expect(described_class.new(RbConfig.ruby, ['-e', 'exit 3']).run.status).to eq(3)
  end

  context 'when silent' do
    it 'captures output and status without printing' do
      command = Umarell::SilentCommand.new(RbConfig.ruby, ['-e', '$stdout.print "out"; $stderr.print "err"; exit 3'])
      result = nil

      expect { result = command.run }.not_to output.to_stdout_from_any_process
      expect(result).to eq(Umarell::Result.new(status: 3, stdout: 'out', stderr: 'err'))
    end

    it 'captures a command that is not installed' do
      expect(Umarell::SilentCommand.new('umarell-missing-command').run.status).to eq(127)
    end
  end
end
