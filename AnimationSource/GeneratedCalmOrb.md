# Calm home orb

Mode: built-in image_gen, edit, transparent background.

PNG: `../YangpacaHome/Assets.xcassets/MainOrbCalmStill.imageset/image.png`
GIF: `../YangpacaHome/OrbAnimations/MainOrbCalm.gif`

Initial prompt:

Edit target: attached main glass memory orb on pedestal. Preserve EXACT silhouette, sphere size/location, pedestal geometry, orange rim and glowing carrot emblem, camera perspective and framing. Transparent background PNG. Replace the very bright tangled golden light trails and dozens of stars INSIDE the sphere with an almost empty clear warm peach glass interior: no stars, no glitter, no light trails, no white explosion at the bottom. Very subtle warm ambient glow only, glass rim and one or two soft white reflections. Keep the sphere center transparent so a user photo can be composited behind the glass. Preserve original dimensions/aspect ratio approximately 506x552. Do not add any mascot or background. Production iOS sprite, straight-on, entire pedestal in frame.

Final refinement prompt:

Edit this orb sprite. Preserve EXACT pixel layout, silhouette, perspective and size of glass sphere and carrot-emblem pedestal. Make it look like a REAL EMPTY TRANSPARENT GLASS SPHERE, NOT a doughnut or hollow ring: the current thick milky white circular band must be removed entirely. The sphere should have only a THIN delicate warm orange glass contour, and 2 small soft translucent reflections near the upper-left and upper-right edges. Across the full sphere face add a very subtle uniformly translucent peach glass film, not opaque white, with NO sharply cut out central hole. The background must be true alpha transparency outside the entire prop AND mostly transparent through the whole glass sphere. Remove ALL stars, sparkles, magical threads, fireworks and bottom bloom. Keep the lower orange-and-cream pedestal and carrot logo completely unchanged, full prop within canvas. No character, no other objects, no text. This is an iOS game sprite; another dynamic photo will be drawn behind the glass. Very clean alpha edges. Same aspect ratio.

Animation: RenderCalmOrb.swift encodes 24 stationary frames (0.12 s each, seamless loop). Only a very faint warm highlight breathes; no stars or trails. Original actor GIFs are retained; the separate world-space orb stays fixed. The latest available memory photo is composed dynamically behind the glass only when the completed-memory bubble is visible. The mission bubble always shows the empty orb. The PNG preserves smooth alpha, with GIF highlights composited at 6% opacity to avoid GIF binary-alpha edges. Reduce Motion uses only the PNG; hidden home pauses playback.
