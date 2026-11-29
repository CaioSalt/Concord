import { Trans } from "@lingui/solid/macro";
import { Show } from "solid-js";

import { useVoice } from "@revolt/rtc";
import { useState } from "@revolt/state";
import {
  parseScreenShareQuality,
  SCREEN_SHARE_FPS,
  ScreenShareResolutionId,
  screenShareQualityName,
} from "@revolt/state/stores/Voice";
import {
  CategoryButton,
  CategorySelectOption,
  Checkbox,
  Column,
  Text,
} from "@revolt/ui";
import { Symbol } from "@revolt/ui/components/utils/Symbol";

/**
 * Concord: resolucao e FPS do compartilhamento de tela escolhidos separadamente
 */
export function ScreenShareOptions() {
  const { voice } = useState();
  const voiceContext = useVoice();

  const resolutions = voiceContext.getScreenShareResolutionOptions();
  const current = () => parseScreenShareQuality(voice.screenShareQuality);

  return (
    <Column>
      <Text class="title">
        <Trans>Screen Share Settings</Trans>
      </Text>
      <CategoryButton.Group>
        <CategoryButton.Select
          icon={<Symbol>screen_share</Symbol>}
          title="Resolução"
          options={
            Object.fromEntries(
              resolutions.map((r) => [r.name, { title: r.fullName }]),
            ) as { [key in ScreenShareResolutionId]: CategorySelectOption }
          }
          value={current().res}
          onUpdate={(res) =>
            (voice.screenShareQuality = screenShareQualityName(
              res as ScreenShareResolutionId,
              current().res === "text" ? 30 : current().fps,
            ))
          }
        />
        <Show when={current().res !== "text"}>
          <CategoryButton.Select
            icon={<Symbol>speed</Symbol>}
            title="Quadros por segundo"
            options={
              Object.fromEntries(
                SCREEN_SHARE_FPS.map((f) => [String(f), { title: `${f} FPS` }]),
              ) as Record<string, CategorySelectOption>
            }
            value={String(current().fps)}
            onUpdate={(fps) =>
              (voice.screenShareQuality = screenShareQualityName(
                current().res,
                Number(fps),
              ))
            }
          />
        </Show>
        <CategoryButton
          icon="blank"
          action={<Checkbox checked={voice.screenShareQualityAsk} />}
          onClick={() =>
            (voice.screenShareQualityAsk = !voice.screenShareQualityAsk)
          }
        >
          <Trans>Always Ask for Screen Share Quality</Trans>
        </CategoryButton>
      </CategoryButton.Group>
    </Column>
  );
}
