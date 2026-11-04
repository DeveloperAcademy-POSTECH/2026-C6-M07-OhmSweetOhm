# First meeting

The launch greeting replaces the previous five-step tutorial and name form. Yangpaca stands centered against an orange backdrop and waves, with a smiling thought bubble above its head. The first tap fades in “양파카와 처음 만난 오늘” and the saved first-meeting date in Korean. A second tap completes the greeting and opens the name form. Confirming the name saves it and opens the A UT story. Neither screen advances automatically.

The first-meeting timestamp is saved only if missing; relaunching preserves it and the existing pet name. Scene time pauses while inactive and the greeting audio stops. Reduce Motion uses a static raised-hand pose and a short text fade. The greeting reuses the cached character model, with an existing character image as the loading-failure fallback. It never accesses the garden, snack inventory, microphone, or daily quota.

## Current UT variant: A

Until the user says A UT is finished, use A as the working variant. Each launch follows splash → “A : 핵심 경험 후 서사” selection → waving/first-meeting onboarding → name entry → four illustrated story cards → attachment guide → home/attached mode. B is not available yet. The UT selection, onboarding and story remain portrait; rotation is enabled when the attachment guide appears.

The story uses the four supplied PNGs unchanged, ordered lonely Yangpaca → bamboo walk → peeking → first meeting. Each page shows its corresponding Korean narration in a white dialogue card near the bottom. Tapping the card or its orange arrow advances one page; the last card opens the attachment guide. Pages never advance automatically, and restarting the app starts a fresh A UT flow while preserving the pet name and first-meeting date.

The name form starts with the saved name (양파카 by default). “이 이름으로 할게요” saves the trimmed name before showing the first story page. Whitespace-only names cannot continue. The form scrolls while the keyboard is visible, and Return dismisses the keyboard without advancing. Each A UT launch shows the name form again.

After the story, the final illustration remains under a black overlay at 80% opacity. The supplied AttachmentGuide.gif loops at the exact screen center, with “아이폰을 돌려 양파카의 얼굴에 붙여보세요” below. Rotating to landscape dismisses the guide and opens the normal landscape face screen. Playback pauses in the background and Reduce Motion shows a still frame.

The name form reuses the 3D character: wave for one second, walk toward the camera for 2.6 seconds, then hold the close-up pose while the name fields appear. Playback starts only after character loading and pauses while inactive. Reduce Motion starts at the final close-up pose. The character framing stays fixed while the keyboard opens.

After the first eye interaction ends (BLE DETACHED or the existing manual close fallback), A UT shows the five post-interaction story pages in portrait: happy walk → holding the memory stone → planting → growing carrot → happy memory. The dialogue card advances manually and the final page opens home. This replaces the reward overlay for that first session only; later sessions keep the normal reward flow. Repeated detach signals cannot restart the story, and attachment notifications cannot interrupt it. Actual BLE sensor transitions still require a device check.

After the fifth post-interaction story page, HomeView appears with an orange memory prompt over a dimmed backdrop. It explains “방금 양파카가 먹은 당근에는 우리가 나눈 이야기가 담겨있어요” and reuses the carrot image. “간식에 담긴 기억보기” dismisses the prompt and opens the existing SnackHistoryView through HomeView navigation; closing the prompt leaves home visible. A UT prepares one persistent onboarding carrot when this button is pressed. It retains the latest real story when available, otherwise uses explicitly labeled sample dialogue.

The first-run memory prompt arms a feeding tutorial only when its history button is used. Returning from that history route reveals HomeView with an 80% black overlay and “아이폰에서도 양파카를 터치해 간식을 줄 수 있어요”. A frozen clone of the actual garden character is rendered above the overlay using the same camera and light, so only Yangpaca stays bright. Tapping that character opens the existing refrigerator/snack store and consumes this tutorial step. Ordinary history visits do not trigger the guide.

In an empty snack store, “간식 모으러 가기” reuses AttachmentGuideView with its story backdrop disabled. The current store stays behind the 80% black overlay, central animated GIF and attachment instruction. Rotation is enabled, and rotating to landscape dismisses the store and opens the existing eye-screen route. Store controls are blocked while the guide is visible.

Completing the character-tap feeding guide saves onboarding.hasCompletedAWorkflow. Further eye sessions use the ordinary reward flow and omit the greeting/lunch/carrot/detachment tutorial. Future launches show splash then home. Settings → 초기화 clears the persistent seed ledger (including consumed snacks and daily quota), pet name, first-meeting date, completion flags, gaze/audio calibration and saved BLE device. It disconnects, recreates the garden and navigation state, and starts splash → A selection again. If the inventory reset cannot be written, reset stops and existing data stays intact.

The A onboarding carrot uses the stable event ID ut-a.onboarding-carrot. It is excluded from the normal daily quota, is not granted again when revisiting or after consumption, and becomes available again only after reset. A storage failure keeps the memory prompt open for retry.

A’s memory button prepares an already-consumed carrot (ut-a.onboarding-eaten-carrot) before opening SnackHistoryView. Its consumedAt is today, so the history screen shows one eaten carrot immediately. The available feeding sample remains separate for the later character-tap tutorial. Both samples are excluded from the daily quota and deduplicated across revisits/relaunches; reset clears both.

A mode’s memory button also adds one already-eaten carrot for the onboarding “손” interaction (source offerHand, happy emotion, evidence/utterance “손”, consumed today). It is deduplicated with ut-a.onboarding-offerhand, excluded from the daily quota, and removed by reset. Real session conversation memories are kept alongside it; the hand sample is available even when no story was captured.

Tapping A’s home feeding guide also prepares one available “손” carrot (ut-a.onboarding-offerhand-snack) before opening the archive. This edible item is distinct from the eaten “손” history record. It keeps the happy emotion and offerHand source, does not use the daily quota, is not refilled after consumption, and is granted again only after reset. If saving fails, the guide stays open and shows an error.

The A/B selection screen includes “디버깅 (패스)”. It marks naming, the main workflow, and both B guides complete, then opens ordinary Home without a feeding or attachment tutorial. The completion persists, so subsequent launches go from splash to Home. Existing names and snack inventory are retained; an unset name resolves to 양파카, and a missing first-meeting date is initialized to today. Settings → 초기화 clears the completion flags and restores mode selection.

After onboarding is complete, detaching the phone (or exiting the manual eye preview) reuses StoryStoneRewardView: the stone illustration and “돌멩이에 우리의 이야기가 담겼어요” replace the seed-count reward popup. Closing returns to Home. B onboarding still continues from its stone popup into the saved snack memory. This presentation change does not award, consume, or rewrite inventory records.
