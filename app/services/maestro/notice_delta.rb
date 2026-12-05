module Maestro
  class NoticeDelta
    Result = Data.define(:same, :signature, :entered, :left) do
      def same?
        same
      end
    end

    def self.compare(previous, current)
      current = stringify(current)
      previous = stringify(previous)
      if current.key?("ids")
        compare_ids(previous, current)
      else
        compare_counts(previous, current)
      end
    end

    def self.stringify(value)
      case value
      when Hash
        value.deep_stringify_keys
      else
        {}
      end
    end

    def self.compare_ids(previous, current)
      current_ids = Array(current["ids"]).map(&:to_s)
      previous_ids = Array(previous["ids"]).map(&:to_s)
      names = stringify(current["names"])
      entered = (current_ids - previous_ids).map { |id| { "id" => id, "name" => names[id].to_s } }
      left = previous_ids - current_ids

      Result.new(
        same: previous.present? && current_ids.sort == previous_ids.sort,
        signature: current_ids.sort.join(","),
        entered: entered,
        left: left
      )
    end

    def self.compare_counts(previous, current)
      keys = current.keys.sort
      same = previous.present? && keys.all? { |key| previous[key].to_i == current[key].to_i }
      signature = keys.map { |key| "#{key}:#{current[key].to_i}" }.join(",")

      Result.new(same: same, signature: signature, entered: [], left: [])
    end
    private_class_method :stringify, :compare_ids, :compare_counts
  end
end
