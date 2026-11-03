# First meeting

The launch greeting replaces the previous five-step tutorial and name form. Yangpaca stands centered against an orange backdrop and waves, with a smiling thought bubble above its head. The first tap fades in “양파카와 처음 만난 오늘” and the saved first-meeting date in Korean. A second tap completes the greeting and opens the name form. Confirming the name saves it and opens the A UT story. Neither screen advances automatically.

The first-meeting timestamp is saved only if missing; relaunching preserves it and the existing pet name. Scene time pauses while inactive and the greeting audio stops. Reduce Motion uses a static raised-hand pose and a short text fade. The greeting reuses the cached character model, with an existing character image as the loading-failure fallback. It never accesses the garden, snack inventory, microphone, or daily quota.

## Current UT variant: A

Until the user says A UT is finished, use A as the working variant. Each launch follows splash → “A : 핵심 경험 후 서사” selection → waving/first-meeting onboarding → name entry → four illustrated story cards → attachment guide → home/attached mode. B is not available yet. The UT selection, onboarding and story remain portrait; rotation is enabled when the attachment guide appears.

The story uses the four supplied PNGs unchanged, ordered lonely Yangpaca → bamboo walk → peeking → first meeting. Each page shows its corresponding Korean narration in a white dialogue card near the bottom. Tapping the card or its orange arrow advances one page; the last card opens the attachment guide. Pages never advance automatically, and restarting the app starts a fresh A UT flow while preserving the pet name and first-meeting date.

The name form starts with the saved name (양파카 by default). “이 이름으로 할게요” saves the trimmed name before showing the first story page. Whitespace-only names cannot continue. The form scrolls while the keyboard is visible, and Return dismisses the keyboard without advancing. Each A UT launch shows the name form again.

After the story, the final illustration remains under a black overlay at 80% opacity. The supplied AttachmentGuide.gif loops at the exact screen center, with “아이폰을 돌려 양파카의 얼굴에 붙여보세요” below. Rotating to landscape dismisses the guide and opens the normal landscape face screen. Playback pauses in the background and Reduce Motion shows a still frame.
