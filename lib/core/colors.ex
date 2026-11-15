defmodule TodoMe.Core.Colors do
  @moduledoc """
  Semantic TODO card colors.

  The `status` column is the status. A leftover legacy `meta["status"]`
  beside a nil column means the status was cleared after memelex's
  migration copied it across, so it is ignored (QA B-050, Q-012).
  """

  alias TodoMe.Core.Dates

  def card_fill(%Memelex.TidBit{} = tidbit, today \\ TodoMe.Core.Clock.today()) do
    status = effective_status(tidbit)

    cond do
      status in [:done, "done"] -> :green
      Dates.overdue?(tidbit, today) -> :red
      status in [:blocked, "blocked"] -> :orange
      status in [:in_progress, "in_progress"] -> :yellow
      status in [:cancelled, "cancelled"] -> :dark_slate_gray
      true -> :grey
    end
  end

  def effective_status(%Memelex.TidBit{status: status}), do: status
end
