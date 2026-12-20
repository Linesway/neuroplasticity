ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Single process: the concurrency test needs real, committed transactions.
    parallelize(workers: 1)

    # ---- tiny factories (explicit > magic; read these!) -------------------
    SEQ = Concurrent::AtomicFixnum.new(0)
    def next_seq = SEQ.increment

    def create_user(role: "scientist", **attrs)
      n = next_seq
      User.create!({ name: "User #{n}", email: "user#{n}@lab.test", password: "password123", role: }.merge(attrs))
    end

    def create_subject(**attrs)
      Subject.create!({ name: "S-#{next_seq}", species: "pig" }.merge(attrs))
    end

    def create_experiment(owner: nil, subject: nil, **attrs)
      Experiment.create!({ title: "Exp #{next_seq}", owner: owner || create_user, subject: subject || create_subject }.merge(attrs))
    end

    def create_part(**attrs)
      Part.create!({ sku: "P-#{next_seq}", name: "Part", quantity_on_hand: 0 }.merge(attrs))
    end

    # Build interleaved int16 LE bytes from per-channel arrays.
    def interleave(channels)
      channels.transpose.flatten.pack("s<*")
    end

    def create_recording(experiment: nil, channels: [[1, 2, 3, 4], [5, 6, 7, 8]], sample_rate_hz: 4, **attrs)
      Recording.create!({ experiment: experiment || create_experiment, channel_count: channels.size,
                          sample_rate_hz:, raw_data: interleave(channels) }.merge(attrs))
    end
  end
end

class ActionDispatch::IntegrationTest
  def auth(user) = { "Authorization" => "Bearer #{user.api_token}" }
  def json = JSON.parse(response.body)
end
