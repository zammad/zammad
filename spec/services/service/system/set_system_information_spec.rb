# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::System::SetSystemInformation do
  subject(:service_result) { described_class.execute(data: variables) }

  let(:required_variables) do
    {
      url:          'http://example.com',
      organization: 'Sample'
    }
  end

  describe 'setting locale' do
    context 'when locale is given' do
      let(:variables) { required_variables.merge(locale_default: 'lt') }

      it 'sets locale' do
        expect { service_result }
          .to change { Setting.get('locale_default') }
          .to('lt')
      end

      it 'does return updated settings' do
        expect(service_result).to include(
          locale_default: 'lt',
          organization:   'Sample',
          http_type:      'http',
          fqdn:           'example.com'
        )
      end
    end

    context 'when locale is given but another parameter is invalid' do
      let(:variables) { required_variables.merge(locale_default: 'lt').tap { it.delete(:url) } }

      it 'does not set locale' do
        expect { service_result }
          .to raise_error(Exceptions::InvalidAttribute)
          .and not_change { Setting.get('locale_default') }
      end
    end

    context 'when locale is not given' do
      let(:variables) { required_variables }

      it 'does not change locale' do
        expect { service_result }.not_to change { Setting.get('locale_default') }
      end
    end
  end

  describe 'setting timezone' do
    context 'when timezone is given' do
      let(:variables) { required_variables.merge(timezone_default: 'Europe/Vilnius') }

      it 'sets timezone' do
        expect { service_result }.to change { Setting.get('timezone_default') }.to('Europe/Vilnius')
      end
    end

    context 'when timezone is not given' do
      let(:variables) { required_variables }

      it 'does not change timezone' do
        expect { service_result }.not_to change { Setting.get('timezone_default') }
      end
    end
  end

  describe 'setting organization name' do
    context 'when organization name is given' do
      let(:variables) { required_variables }

      it 'sets organization name' do
        expect { service_result }.to change { Setting.get('organization') }.to('Sample')
      end
    end

    context 'when organization name is given but another parameter is invalid' do
      let(:variables) { required_variables.tap { it.delete(:url) } }

      it 'does not set organization name' do
        expect { service_result }
          .to raise_error(Exceptions::InvalidAttribute)
          .and not_change { Setting.get('organization') }
      end
    end

    context 'when organization name is not valid' do
      let(:variables) { required_variables.merge(organization: ' ') }

      it 'returns an error' do
        expect { service_result }.to raise_error(Exceptions::MissingAttribute)
      end
    end

    context 'when organization name is not given' do
      let(:variables) { required_variables.tap { it.delete(:organization) } }

      it 'returns an error' do
        expect { service_result }.to raise_error(Exceptions::MissingAttribute)
      end
    end
  end

  describe 'setting http type & FQDN' do
    context 'when url is given' do
      let(:variables) { required_variables }

      it 'sets service name' do
        expect { service_result }
          .to change { [Setting.get('http_type'), Setting.get('fqdn')] }
          .to(['http', 'example.com'])
      end

      context 'when system is online service' do
        before { Setting.set('system_online_service', true) }

        it 'does not set http type & FQDN' do
          expect { service_result }
            .not_to change { [Setting.get('http_type'), Setting.get('fqdn')] }
        end
      end
    end

    context 'when url is given but another parameter is invalid' do
      let(:variables) { required_variables.tap { it.delete(:organization) } }

      it 'does not set http type & FQDN' do
        expect { service_result }
          .to raise_error(Exceptions::MissingAttribute)
          .and not_change { [Setting.get('http_type'), Setting.get('fqdn')] }
      end
    end

    context 'when url is not valid' do
      let(:variables) { required_variables.merge(url: 'meh') }

      it 'returns an error' do
        expect { service_result }.to raise_error(Exceptions::InvalidAttribute)
      end
    end

    context 'when url is not given' do
      let(:variables) { required_variables.tap { it.delete(:url) } }

      it 'returns an error' do
        expect { service_result }.to raise_error(Exceptions::InvalidAttribute)
      end
    end
  end

  describe 'setting logo' do
    let(:image_data) { Rails.root.join('test/data/image/1000x1000.png').binread }

    before do
      freeze_time

      allow(Service::SystemAssets::ProductLogo)
        .to receive(:store_one)
        .and_call_original
    end

    context 'when logo is given' do
      let(:variables) { required_variables.merge(logo: image_data) }

      it 'sets updates logo and sets logo timestamp' do
        expect { service_result }
          .to change { Setting.get('product_logo') }
          .to(Time.current.to_i)
      end

      it 'stores both original and resized logos' do
        service_result
        expect(Service::SystemAssets::ProductLogo).to have_received(:store_one).twice
      end
    end

    context 'when logo is given but another parameter is invalid' do
      let(:variables) { required_variables.merge(logo: image_data).tap { it.delete(:url) } }

      it 'does not store logo to storage', :aggregate_failures do
        expect { service_result }.to raise_error(Exceptions::InvalidAttribute)
        expect(Service::SystemAssets::ProductLogo).not_to have_received(:store_one)
      end
    end

    context 'when logo is given but not supported' do
      let(:variables) { required_variables.merge(logo: "%PDF-1.4\n", locale_default: 'lt') }

      it 'raises an error for the logo and changes nothing', :aggregate_failures do
        expect { service_result }
          .to raise_error(Exceptions::InvalidAttribute, %r{The uploaded file is not a supported image}) { expect(it.attribute).to eq('logo') }
          .and not_change { Setting.get('product_logo') }
          .and not_change { Setting.get('locale_default') }
      end
    end

    context 'when only the resized logo is given but not supported' do
      let(:variables) { required_variables.merge(logo_resize: "%PDF-1.4\n") }

      it 'raises an error for the logo', :aggregate_failures do
        expect { service_result }.to raise_error(Exceptions::InvalidAttribute) { expect(it.attribute).to eq('logo') }
      end
    end

    context 'when an SVG logo is given' do
      let(:variables) { required_variables.merge(logo: Rails.public_path.join('assets/images/icons/rss.svg').binread) }

      it 'sets logo timestamp' do
        expect { service_result }.to change { Setting.get('product_logo') }.to(Time.current.to_i)
      end
    end

    context 'when logo is not given' do
      let(:variables) { required_variables }

      it 'does not set logo timestamp' do
        expect { service_result }
          .not_to change { Setting.get('product_logo') }
      end

      it 'does not store logo to storage' do
        service_result

        expect(Service::SystemAssets::ProductLogo).not_to have_received(:store_one)
      end
    end
  end
end
