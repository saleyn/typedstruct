defmodule TypedStruct.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    # Install the record-aware Inspect.Tuple implementation if enabled.
    if TypedStruct.RecordInspect.enabled?() do
      :ok = TypedStruct.RecordInspect.install()
    end

    Supervisor.start_link([], strategy: :one_for_one, name: TypedStruct.Supervisor)
  end

  # Runs after the supervision tree stops. Put the stdlib's Inspect.Tuple back
  # so that stopping the application leaves no override behind.
  @impl true
  def stop(_state) do
    :ok = TypedStruct.RecordInspect.restore()
  end
end
