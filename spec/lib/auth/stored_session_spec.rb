# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Auth::StoredSession do
  describe '.terminated?' do
    subject(:terminated) { described_class.terminated?(session_id) }

    # A client session written before the id was carried along has none, and keeps being served.
    context 'without a stored session id' do
      let(:session_id) { nil }

      it { is_expected.to be(false) }
    end

    context 'with a stored session' do
      let(:session)    { create(:active_session) }
      let(:session_id) { session.session_id }

      it { is_expected.to be(false) }

      context 'when the session was terminated' do
        before { session.destroy! }

        it { is_expected.to be(true) }
      end
    end
  end
end
