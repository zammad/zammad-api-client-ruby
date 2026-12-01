# frozen_string_literal: true

# What permitted `ActionController::Parameters` are to this gem, without
# Rails: not a Hash, and converting to one with String keys through `to_hash`,
# all the way down.
class StrongParameters
  def initialize(**values)
    @values = values
  end

  def to_hash
    @values.to_h { |key, value| [key.to_s, value.is_a?(self.class) ? value.to_hash : value] }
  end
end
