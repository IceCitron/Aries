# ARIES

Light-monochrome Roblox Studio UI prototype for the Bee Swarm Simulator Remake.

## Installation
1. Open your own copy of the remake in Roblox Studio.
2. Insert a **LocalScript** into **StarterPlayer > StarterPlayerScripts**.
3. Paste the contents of `Main.lua` into that LocalScript.
4. Press **Play** and choose **Farming > Walk to nearest flower**.

The navigation looks for `Workspace.Zones.Flowers` and walks to a nearby flower using PathfindingService. This path is based on the remake's reported hierarchy, but **has not been runtime verified**.

Auto Convert, Tokens, and Quests are interface placeholders. The client code only runs in Roblox Studio.

## Remote loader
The repository is private. Unauthenticated raw GitHub URLs will not fetch private code. A public release would be needed before a raw-URL one-line loader could work; a one-line Studio-compatible alternative is a published Roblox ModuleScript.

Do not paste GitHub access tokens into Roblox scripts.
