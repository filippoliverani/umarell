# frozen_string_literal: true

describe Umarell::QualityLimits do
  let(:limits) { { smells: 196, debt_minutes: 18_130, complexity_per_1000_lines: 117.0 } }

  it 'reports nothing when every reading is at its limit' do
    expect(described_class.new(limits, limits).failures).to eq({})
  end

  it 'reads each reading against its limit and offers a lower one past the margin' do
    readings = { smells: 150, debt_minutes: 17_500, complexity_per_1000_lines: 115.0 }

    expect(described_class.new(readings, limits).summary).to eq(
      ['Smells: 150, the limit is 196. It can come down to 160.',
       'Technical debt: 17,500 min, the limit is 18,130',
       'Complexity per 1,000 lines: 115.0, the limit is 117.0']
    )
  end

  it 'offers lower debt and complexity limits with 5% and 2% headroom' do
    readings = { smells: 196, debt_minutes: 17_000, complexity_per_1000_lines: 110.0 }

    expect(described_class.new(readings, limits).summary).to eq(
      ['Smells: 196, the limit is 196',
       'Technical debt: 17,000 min, the limit is 18,130. It can come down to 17,850.',
       'Complexity per 1,000 lines: 110.0, the limit is 117.0. It can come down to 112.2.']
    )
  end

  it 'leaves out a reading whose limit is not set' do
    readings = { smells: 200, debt_minutes: 99_999, complexity_per_1000_lines: 999.0 }
    checked = described_class.new(readings, { smells: 196 })

    expect(checked.summary).to eq(['Smells: 200, the limit is 196'])
    expect(checked.failures).to eq({ smells: 'Smells: 200, the limit is 196 (4 over)' })
  end
end
