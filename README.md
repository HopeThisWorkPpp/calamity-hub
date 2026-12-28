# calamity-hub

Executor script for Calamity (PlaceId 92364864530407). Built from the PlaceVersion 1345 dump and the client source.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/HopeThisWorkPpp/calamity-hub/main/calamity.lua"))()
```

`capture.lua` logs FireServer / InvokeServer args. Run it, do the thing the hub cannot see yet, send `calamity_capture.txt` back.

Not in this build, because the dump has no call for them: insta kill, no stun, no knockback, no jump cooldown, network ownership, boss timers, auto skills, chokeout arguments, hand-over.
