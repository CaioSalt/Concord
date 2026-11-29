import { createFormControl, createFormGroup } from "solid-forms";
import { createMemo, createSignal } from "solid-js";

import { useClient } from "@revolt/client";
import { useVoice } from "@revolt/rtc";
import { useNavigate } from "@revolt/routing";
import {
  Avatar,
  Column,
  Dialog,
  DialogProps,
  Form2,
  Row,
  Text,
  TextField,
} from "@revolt/ui";

import { useModals } from "..";
import { Modals } from "../types";

/**
 * Concord: adicionar mais pessoas a uma chamada privada (como no Discord).
 *
 * - Numa DM: cria um grupo com as duas pessoas da DM + os amigos escolhidos,
 *   leva a chamada para o grupo e marca todo mundo para entrar.
 * - Num grupo: adiciona os amigos escolhidos e marca eles na conversa.
 */
export function AddPeopleToCallModal(
  props: DialogProps & Modals & { type: "add_people_to_call" },
) {
  const client = useClient();
  const voice = useVoice();
  const navigate = useNavigate();
  const { showError } = useModals();

  const isDM = () => props.channel.type === "DirectMessage";

  const form = createFormGroup({
    users: createFormControl([] as string[], { required: true }),
  });

  /** Pessoas que ja estao na conversa */
  const alreadyIn = createMemo(() => {
    if (isDM()) {
      return new Set(
        [props.channel.recipient?.id, client().user?.id].filter(
          Boolean,
        ) as string[],
      );
    }
    return props.channel.recipientIds;
  });

  const [filter, setFilter] = createSignal("");
  const filterLowercase = createMemo(() => filter().toLowerCase());

  const users = createMemo(() =>
    client()
      .users.filter((user) => user.relationship === "Friend")
      .filter((user) => !alreadyIn().has(user.id))
      .filter((user) =>
        user.displayName.toLowerCase().includes(filterLowercase()),
      )
      .toSorted((a, b) => a.displayName.localeCompare(b.displayName))
      .map((user) => ({ item: user, value: user.id })),
  );

  function groupName(ids: string[]) {
    const names = ids
      .map((id) => client().users.get(id)?.displayName)
      .filter(Boolean) as string[];
    const name = names.join(", ");
    return name.length > 32 ? name.slice(0, 31) + "…" : name;
  }

  async function onSubmit() {
    const picked = form.controls.users.value;
    if (!picked.length) return;

    try {
      const me = client().user!;

      if (isDM()) {
        const other = props.channel.recipient!;
        const members = [other.id, ...picked];

        const group = await client().channels.createGroup(
          groupName([me.id, ...members]),
          members,
        );

        await group.sendMessage(
          `📞 ${members.map((id) => `<@${id}>`).join(" ")} entra na chamada!`,
        );
        await props.channel
          .sendMessage(`📞 A chamada continua no grupo <#${group.id}>.`)
          .catch(() => {});

        props.onClose();
        navigate(group.path);
        await voice.connect(group, undefined, members);
      } else {
        for (const id of picked) {
          await props.channel.addMember(id);
        }

        await props.channel.sendMessage(
          `📞 ${picked.map((id) => `<@${id}>`).join(" ")} entra na chamada!`,
        );

        props.onClose();
      }
    } catch (err) {
      showError(err);
    }
  }

  const submit = Form2.useSubmitHandler(form, onSubmit);

  return (
    <Dialog
      minWidth={420}
      show={props.show}
      onClose={props.onClose}
      title="Adicionar pessoas à chamada"
      actions={[
        { text: "Cancelar" },
        {
          text: isDM() ? "Criar grupo e chamar" : "Adicionar",
          onClick: () => {
            onSubmit();
            return false;
          },
          isDisabled: !Form2.canSubmit(form),
        },
      ]}
      isDisabled={form.isPending}
    >
      <form onSubmit={submit}>
        <Column>
          <Text class="label">
            {isDM()
              ? "Vamos criar um grupo com vocês e os amigos escolhidos, e a chamada continua lá."
              : "Os amigos escolhidos entram no grupo e são marcados para a chamada."}
          </Text>

          <TextField
            value={filter()}
            variant="filled"
            placeholder="Procurar amigos..."
            onKeyUp={(e) => setFilter(e.currentTarget.value)}
          />

          <Form2.VirtualSelect
            items={users()}
            control={form.controls.users}
            multiple
          >
            {(item) => (
              <Row align>
                <Avatar
                  src={item.animatedAvatarURL}
                  fallback={item.displayName}
                  size={24}
                />{" "}
                <span>{item.displayName}</span>
              </Row>
            )}
          </Form2.VirtualSelect>
        </Column>
      </form>
    </Dialog>
  );
}
