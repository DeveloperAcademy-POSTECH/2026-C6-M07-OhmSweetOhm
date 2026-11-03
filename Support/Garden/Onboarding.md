# Guided onboarding

NamingOnboardingView now hosts five steps: playful introduction, a sample positive story, seed/garden growth, interactive demo feeding, and saved-name entry. OnboardingProgress owns the transitions; timed scenes wait for a tap rather than automatically advancing. Skip leads directly to naming. The naming form preserves AppPreferences storage, the default name and a fixed layout while the keyboard is visible.

The introduction uses the cached 3D character, peeking from both edges and bouncing into the center before waving. Empathy shows an example speech bubble with a happy artwork response and body motion. The seed scene shrinks the sentence into a glowing seed, reveals a cloned 3D garden, and changes the onion demonstration bed from empty to sprout to onion. The live garden's growth, pose and camera are never changed by this clone.

The memory step accepts either a local drag onto the character or a tap on the demonstration onion, then reuses FeedingMemoryAscensionView with an in-memory Seed. No actual snack is awarded or consumed, no microphone permission is needed, and the daily quota is untouched. The progress state prevents repeated feeding.

Scene time and audio pause/stop while inactive; Reduce Motion replaces travel and bouncing with static poses and shorter transitions. Greeting and happy sounds use EmotionSoundPlayer from AttachedMode. The 3D model retains its original eyes, with the positive reaction also represented by the existing Happy artwork.
