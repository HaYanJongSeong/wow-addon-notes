-- Minimal extracted-compatible stub for the range-dot harness (stock file unavailable on the Linux host).
-- Provides only the two chunks overlays/y-range-dot-deck/verify.lua extracts:
-- the RANGE_INDICATOR glyph assignment and ActionButton_UpdateRangeIndicator
-- with Blizzard semantics: shown only when a range check was performed
-- (2nd arg), gray ACTIONBAR_HOTKEY_FONT_COLOR in range (3rd arg), red out of range.
RANGE_INDICATOR = '●'
local _rangeStubOnly = true
function ActionButton_UpdateRangeIndicator(button, isInRange, inRange)
	if isInRange then
		button.HotKey:SetVertexColor((inRange and ACTIONBAR_HOTKEY_FONT_COLOR or RED_FONT_COLOR):GetRGB())
		button.HotKey:Show()
	else
		button.HotKey:Hide()
	end
end
function ActionBarActionButtonMixin:UpdateActionCombatRangeIndication()
end
