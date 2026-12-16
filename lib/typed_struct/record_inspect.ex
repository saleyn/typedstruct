defmodule TypedStruct.RecordInspect do
  @moduledoc false

  # Pretty-prints typed records (tuples tagged with a registered atom) by
  # replacing Elixir's Inspect.Tuple implementation at runtime.
  #
  # A build-time `defimpl Inspect, for: Tuple` produces an Elixir.Inspect.Tuple
  # module that duplicates the one in the elixir application, and `mix release`
  # refuses to build such a release (issue #18). So the implementation is
  # compiled from quoted code by install/0, and restore/0 reloads the original
  # beam from disk.

  @installed_key {__MODULE__, :installed}

  # A plain module rather than defimpl: defimpl warns that the consolidated
  # Inspect protocol ignores it. Inspect dispatch calls Inspect.Tuple.inspect/2
  # by name.
  @impl_ast (quote do
               defmodule Elixir.Inspect.Tuple do
                 @moduledoc false

                 def inspect(tuple, opts), do: TypedStruct.RecordInspect.to_doc(tuple, opts)
               end
             end)

  @doc """
  Returns true if record printing should be installed, according to the
  `:inspect_records` setting of the `:typedstruct` application (the legacy
  `:typed_struct` key is honored as a fallback - this will be deprecated at
  some point in the future). Defaults to true.
  """
  def enabled? do
    Application.get_env(
      :typedstruct,
      :inspect_records,
      Application.get_env(:typed_struct, :inspect_records, true)
    )
  end

  @doc "Returns true if the record-aware Inspect.Tuple implementation is installed."
  def installed? do
    :persistent_term.get(@installed_key, false)
  end

  @doc """
  Replaces `Inspect.Tuple` with the record-aware implementation. Idempotent.

  Old code of `Inspect.Tuple` is purged, so any process still executing it is
  killed.
  """
  def install do
    if installed?() do
      :ok
    else
      ignore_conflict? = Code.compiler_options()[:ignore_module_conflict]
      _ = Code.compiler_options(ignore_module_conflict: true)

      try do
        register_loaded_records()
        :code.purge(Elixir.Inspect.Tuple)
        _ = Code.compile_quoted(@impl_ast, __ENV__.file)
        :code.purge(Elixir.Inspect.Tuple)
        :persistent_term.put(@installed_key, true)
        :ok
      after
        _ = Code.compiler_options(ignore_module_conflict: ignore_conflict?)
      end
    end
  end

  @doc """
  Restores the original `Inspect.Tuple` code, read from the elixir application's
  beam file on disk. Idempotent.

  Old code of the record-aware implementation is purged, so any process still
  executing it is killed.
  """
  def restore do
    if installed?() do
      case :code.get_object_code(Elixir.Inspect.Tuple) do
        {_module, binary, file} ->
          :code.purge(Elixir.Inspect.Tuple)
          {:module, _} = :code.load_binary(Elixir.Inspect.Tuple, file, binary)
          :code.purge(Elixir.Inspect.Tuple)
          :persistent_term.erase(@installed_key)
          :ok

        :error ->
          {:error, :object_code_not_found}
      end
    else
      :ok
    end
  end

  @doc false
  def register_records(records) do
    Enum.each(records, fn {tag, metadata} ->
      :persistent_term.put({:typed_record_fields, tag}, metadata)
    end)
  end

  # Registers the records of the loaded applications that depend on TypedStruct.
  # The metadata is read from the persisted :typed_record_meta attribute of each
  # beam file, so the modules are not loaded. Records in modules that are loaded
  # later register themselves through @on_load.
  defp register_loaded_records do
    for {app, _description, _vsn} <- Application.loaded_applications(),
        uses_typedstruct?(app),
        {:ok, modules} <- [:application.get_key(app, :modules)],
        module <- modules do
      register_records(beam_records(module))
    end

    :ok
  end

  defp uses_typedstruct?(app) do
    case :application.get_key(app, :applications) do
      {:ok, deps} -> app == :typedstruct or :typedstruct in deps
      :undefined -> false
    end
  end

  defp beam_records(module) do
    with file when is_list(file) <- :code.which(module),
         {:ok, {_module, [attributes: attributes]}} <- :beam_lib.chunks(file, [:attributes]) do
      Keyword.get(attributes, :typed_record_meta, [])
    else
      _ -> []
    end
  end

  @doc false
  def to_doc(tuple, opts) do
    case record_metadata(tuple) do
      nil -> tuple_doc(tuple, opts)
      {tag, metadata} -> record_doc(tuple, tag, metadata, opts)
    end
  end

  defp record_metadata(tuple) when tuple_size(tuple) > 1 do
    tag = elem(tuple, 0)

    if is_atom(tag) do
      case :persistent_term.get({:typed_record_fields, tag}, nil) do
        %{count: count} = metadata when count + 1 == tuple_size(tuple) -> {tag, metadata}
        _ -> nil
      end
    end
  end

  defp record_metadata(_tuple), do: nil

  defp record_doc(tuple, tag, %{fields: fields, module: module}, opts) do
    [_tag | values] = Tuple.to_list(tuple)
    inner_docs = fields |> Enum.zip(values) |> Enum.map(&field_doc(&1, opts))

    Inspect.Algebra.container_doc(
      "#{module}.#{tag}(",
      inner_docs,
      ")",
      opts,
      fn doc, _ -> doc end,
      separator: ","
    )
  end

  defp field_doc({key, value}, opts) do
    Inspect.Algebra.concat([Atom.to_string(key), ": ", Inspect.Algebra.to_doc(value, opts)])
  end

  # Calls a 1.19+ Inspect.Algebra function by a name passed in at run time, so that
  # analysis against older Elixir versions does not report it as missing.
  defp call_algebra(fun, args), do: apply(Inspect.Algebra, fun, args)

  defp modern_inspect? do
    Code.ensure_loaded?(Inspect.Algebra) and
      function_exported?(Inspect.Algebra, :container_doc_with_opts, 6)
  end

  # Same output as the stdlib's Inspect.Tuple for non-record tuples.
  defp tuple_doc(tuple, opts) do
    open = Inspect.Algebra.color("{", :tuple, opts)
    close = Inspect.Algebra.color("}", :tuple, opts)
    separator = Inspect.Algebra.color(",", :tuple, opts)
    elements = Tuple.to_list(tuple)

    # Inspect.Algebra.to_doc_with_opts/2 and container_doc_with_opts/6 were added
    # in Elixir 1.19; they thread inspect options (such as :limit) across elements.
    if modern_inspect?() do
      to_doc = fn term, term_opts -> call_algebra(:to_doc_with_opts, [term, term_opts]) end

      call_algebra(:container_doc_with_opts, [
        open,
        elements,
        close,
        opts,
        to_doc,
        [separator: separator, break: :flex]
      ])
    else
      Inspect.Algebra.container_doc(
        open,
        elements,
        close,
        opts,
        &Inspect.Algebra.to_doc/2,
        separator: separator,
        break: :flex
      )
    end
  end
end
