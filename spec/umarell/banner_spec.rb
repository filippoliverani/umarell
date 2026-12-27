# frozen_string_literal: true

describe Umarell::Banner do
  let(:terminal) { instance_double(IO, tty?: true) }
  let(:pipe) { instance_double(IO, tty?: false) }

  it 'colours its lines on a terminal' do
    expect(format(described_class.style(:accent, terminal, {}), 'x'))
      .to eq("\e[1;94m~~~~~~~ [Umarell] x\e[0m")
  end

  it 'draws a line for the state of its tool' do
    styles = %i[failed advisory passed skipped].map { |state| described_class.style(state, terminal, {}) }

    expect(styles.map { |style| style[/\e\[[\d;]+m/] }).to eq(["\e[1;31m", "\e[33m", "\e[32m", "\e[2m"])
  end

  it 'prints plain lines on a dumb terminal' do
    expect(format(described_class.style(:failed, terminal, { 'TERM' => 'dumb' }), 'x')).to eq('~~~~~~~ [Umarell] x')
  end

  it 'prints plain lines when NO_COLOR is set' do
    expect(format(described_class.style(:failed, terminal, { 'NO_COLOR' => '1' }), 'x'))
      .to eq('~~~~~~~ [Umarell] x')
  end

  it 'ignores an empty NO_COLOR' do
    expect(format(described_class.style(:accent, terminal, { 'NO_COLOR' => '' }), 'x'))
      .to eq("\e[1;94m~~~~~~~ [Umarell] x\e[0m")
  end

  it 'colours its lines in a pipe when FORCE_COLOR is set' do
    expect(format(described_class.style(:failed, pipe, { 'FORCE_COLOR' => '1' }), 'x'))
      .to eq("\e[1;31m~~~~~~~ [Umarell] x\e[0m")
  end

  it 'prints plain lines in a pipe when FORCE_COLOR is 0' do
    expect(format(described_class.style(:failed, pipe, { 'FORCE_COLOR' => '0' }), 'x')).to eq('~~~~~~~ [Umarell] x')
  end

  it 'prints plain lines when NO_COLOR and FORCE_COLOR are both set' do
    expect(format(described_class.style(:failed, pipe, { 'NO_COLOR' => '1', 'FORCE_COLOR' => '1' }), 'x'))
      .to eq('~~~~~~~ [Umarell] x')
  end

  it 'colours its lines on a dumb terminal when FORCE_COLOR is set' do
    expect(format(described_class.style(:failed, terminal, { 'TERM' => 'dumb', 'FORCE_COLOR' => '1' }), 'x'))
      .to eq("\e[1;31m~~~~~~~ [Umarell] x\e[0m")
  end
end
