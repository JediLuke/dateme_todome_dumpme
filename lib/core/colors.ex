defmodule TodoMe.Core.Colors do
  @moduledoc "Semantic TODO card colors with safe legacy-status display fallback."

  alias TodoMe.Core.Dates

  def card_fill(%Memelex.TidBit{} = tidbit, today \\ Date.utc_today()) do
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

  def effective_status(%Memelex.TidBit{status: status}) when not is_nil(status), do: status

  def effective_status(%Memelex.TidBit{meta: [meta | _rest]}) when is_map(meta) do
    Map.get(meta, "status")
  end

  def effective_status(%Memelex.TidBit{}), do: nil
end
