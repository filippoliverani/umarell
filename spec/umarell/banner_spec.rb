# frozen_string_literal: true

describe Umarell::Banner do
  let(:terminal) { instance_double(IO, tty?: true) }

  it 'colours its lines on a terminal' do
    expect(described_class.line('x', described_class.style(terminal, {})))
      .to eq("\e[1;94m~~~~~~~ [Umarell] x\e[0m")
  end

  it 'prints plain lines when NO_COLOR is set' do
    expect(described_class.line('x', described_class.style(terminal, { 'NO_COLOR' => '1' })))
      .to eq('~~~~~~~ [Umarell] x')
  end

  it 'ignores an empty NO_COLOR' do
    expect(described_class.line('x', described_class.style(terminal, { 'NO_COLOR' => '' })))
      .to eq("\e[1;94m~~~~~~~ [Umarell] x\e[0m")
  end
end
