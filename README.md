# ARIES

Light-monochrome Roblox Studio UI prototype for the Bee Swarm Simulator Remake.

## Installation
1. Open your own copy of the remake in Roblox Studio.
2. Insert a **LocalScript** into **StarterPlayer > StarterPlayerScripts**.
3. Paste the contents of `Main.lua` into that LocalScript.
4. Press **Play** and choose **Farming > Walk to nearest flower**.

The navigation looks for `Workspace.Zones.Flowers` and walks to a nearby flower using PathfindingService. This path is based on the remake's reported hierarchy, but **has not been runtime verified**.

Auto Convert, Tokens, and Quests are interface placeholders. The client code is not restricted to Roblox Studio, but has only been designed around the remake's flower hierarchy and has not been tested in the original Bee Swarm Simulator.

## Remote loader
The repository is public. For an executor environment that supports HttpGet and loadstring, use:\n\n```lua\nloadstring(game:HttpGet("https://raw.githubusercontent.com/IceCitron/Aries/main/Loader.lua"))()\n```\n\nRoblox Studio LocalScripts do not provide executor-specific loading APIs; paste Main.lua in StarterPlayerScripts for Studio testing.

Do not paste GitHub access tokens into Roblox scripts.
