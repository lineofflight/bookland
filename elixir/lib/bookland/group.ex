defmodule Bookland.Group do
  @moduledoc """
  A registration group in a range snapshot, such as `"979"`, `"8"` and `"United States"`.
  """

  @enforce_keys [:prefix, :group, :name]
  defstruct [:prefix, :group, :name]

  @type t :: %__MODULE__{
          prefix: String.t(),
          group: String.t(),
          name: String.t()
        }
end
