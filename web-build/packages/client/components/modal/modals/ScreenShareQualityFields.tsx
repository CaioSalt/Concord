import { createFormControl, IFormControl } from "solid-forms";
import { createEffect, Show } from "solid-js";

import {
  parseScreenShareQuality,
  SCREEN_SHARE_FPS,
  ScreenShareResolutionId,
  screenShareQualityName,
} from "@revolt/state/stores/Voice";
import { Column, Form2, Text } from "@revolt/ui";

/**
 * Concord: escolha de resolucao e FPS do compartilhamento de tela.
 * Escreve o resultado ("1080p@60") no `control` recebido.
 */
export function ScreenShareQualityFields(props: {
  resolutions: { name: string; fullName: string }[];
  control: IFormControl<string>;
}) {
  // eslint-disable-next-line solid/reactivity
  const initial = parseScreenShareQuality(props.control.value);

  const res = createFormControl<string>(
    // eslint-disable-next-line solid/reactivity
    props.resolutions.some((r) => r.name === initial.res)
      ? initial.res
      : (props.resolutions[0]?.name ?? "720p"),
  );
  const fps = createFormControl<string>(
    String(initial.res === "text" ? 30 : initial.fps),
  );

  createEffect(() =>
    props.control.setValue(
      screenShareQualityName(
        res.value as ScreenShareResolutionId,
        Number(fps.value),
      ),
    ),
  );

  return (
    <Column>
      <Text class="label">Resolução</Text>
      <Form2.ButtonGroup
        control={res}
        buttonDefinitions={props.resolutions.map((r) => ({
          children: r.fullName,
          value: r.name,
        }))}
      />

      <Show when={res.value !== "text"}>
        <Text class="label">Quadros por segundo</Text>
        <Form2.ButtonGroup
          control={fps}
          buttonDefinitions={SCREEN_SHARE_FPS.map((f) => ({
            children: `${f} FPS`,
            value: String(f),
          }))}
        />
      </Show>

      <Text size="small">
        <Show
          when={res.value !== "text"}
          fallback="Resolução da tela a 5 FPS: ideal para ler texto e código."
        >
          Qualidades altas (1440p, 60 FPS) deixam a imagem mais fluida, mas
          usam mais internet de quem compartilha e de quem assiste.
        </Show>
      </Text>
    </Column>
  );
}
