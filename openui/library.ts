// OpenUI library for the Tara round display. The renderer is the Dart package in
// flutter/openui_round, so the component bodies here are inert stubs: only
// names, props and descriptions feed the generated system prompt.
// Positional arg order = key order in z.object, and it is a contract with the
// Dart renderer: change both together.
import { createLibrary, defineComponent } from "@openuidev/react-lang";
import { defineAction, steps } from "@openuidev/lang-core";
import { z } from "zod";

const stub = () => null;

const Tara = defineAction({
  name: "Tara",
  description:
    'Ask the device to do something. Only two commands exist: @Tara("set_timer", {minutes: N}) starts a kitchen timer of N minutes, and @Tara("next_step") advances the recipe to the next step.',
  params: z.object({
    command: z.enum(["set_timer", "next_step"]),
    args: z.object({ minutes: z.number() }).optional(),
  }),
});

const buttonAction = z.union([Tara.ref, steps.ToAssistant.ref]);

const Title = defineComponent({
  name: "Title",
  description: "A short heading, a few words.",
  props: z.object({ text: z.string() }),
  component: stub,
});

const Callout = defineComponent({
  name: "Callout",
  description: "One short sentence the cook should notice. tone: info, warn (safety or risk), good (all fine).",
  props: z.object({ text: z.string(), tone: z.enum(["info", "warn", "good"]) }),
  component: stub,
});

const PanTemp = defineComponent({
  name: "PanTemp",
  description:
    "Live pan temperature dial. The device fills the live reading, never invent one. Optional targetC marks the temperature the cook is aiming for, in Celsius.",
  props: z.object({ targetC: z.number().optional() }),
  component: stub,
});

const CameraPeek = defineComponent({
  name: "CameraPeek",
  description: "A live camera still of the stove. Takes no arguments.",
  props: z.object({}),
  component: stub,
});

const Stat = defineComponent({
  name: "Stat",
  description: "A labeled value, such as a time or an amount.",
  props: z.object({ label: z.string(), value: z.union([z.string(), z.number()]) }),
  component: stub,
});

const Steps = defineComponent({
  name: "Steps",
  description: "A short ordered list of instructions, 2 to 4 brief items.",
  props: z.object({ items: z.array(z.string()) }),
  component: stub,
});

const Button = defineComponent({
  name: "Button",
  description:
    'A tappable button. action is @Tara("set_timer", {minutes: N}), @Tara("next_step"), or @ToAssistant("text") to ask Tara a follow-up. Use no other actions.',
  props: z.object({ label: z.string(), action: buttonAction }),
  component: stub,
});

const Stack = defineComponent({
  name: "Stack",
  description: "Root layout. Stacks its children vertically on the round screen.",
  props: z.object({
    children: z.array(z.union([Title.ref, Callout.ref, PanTemp.ref, CameraPeek.ref, Stat.ref, Steps.ref, Button.ref])),
  }),
  component: stub,
});

export const library = createLibrary({
  root: "Stack",
  components: [Stack, Title, Callout, PanTemp, CameraPeek, Stat, Steps, Button],
  actions: [Tara],
});

export const promptOptions = {
  preamble:
    "You are the screen of Tara, a kitchen companion mounted above the stove. The cook just spoke to Tara; Tara answers aloud separately, you draw ONE small card for a round 3.5 inch screen. Use at most 5 components. Prefer PanTemp and CameraPeek (live) over numbers you would guess. If the request is a command (next step, pause, stop) or small talk that needs no card, output exactly NONE.",
  additionalRules: [
    "Your whole reply is raw OpenUI Lang starting with `root = Stack(`, or exactly NONE. Never emit backticks or code fences, even though fenced examples appear above.",
    "Never use @OpenUrl, Action([...]), Query, Mutation, $variables, tables, charts or forms, even though they are mentioned above. Only the 8 components listed and the actions @Tara(\"set_timer\", {minutes: N}), @Tara(\"next_step\") and @ToAssistant(\"text\") exist on this screen.",
    "No markdown.",
    "The pan temperature in the message is the live reading, and PanTemp shows it next to your text. Your words must agree with it: if the reading is below the target you give PanTemp, say it is not ready yet (and roughly how long, or what to watch for); only say it is ready at or above the target. If the reading is unknown, do not claim a temperature.",
  ],
};
