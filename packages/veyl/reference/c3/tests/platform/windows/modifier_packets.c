// Deterministic native modifier snapshots; no keyboard state or settings changed.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../../../src/platform/windows/native/input_modifiers.h"
static SHORT keys[256];
static uint32_t calls;
static void require(int value, int code) {
    if (!value) { fprintf(stderr, "MODIFIER PACKET CHECK FAILED: %d\n", code); exit(code); }
}
static SHORT WINAPI fake_state(int vk) { require(vk >= 0 && vk < 256, 1); ++calls; return keys[vk]; }
int main(void) {
    const UINT modifiers[] = {VK_SHIFT, VK_LSHIFT, VK_RSHIFT, VK_CONTROL, VK_LCONTROL, VK_RCONTROL,
        VK_MENU, VK_LMENU, VK_RMENU, VK_LWIN, VK_RWIN};
    for (uint32_t i = 0; i < sizeof(modifiers) / sizeof(modifiers[0]); ++i) require(input_modifier_message(modifiers[i]), 2);
    require(!input_modifier_message('A') && !input_modifier_message(VK_CAPITAL) && !input_modifier_message(256), 3);
    require(input_reserved_system_key(VK_F4) && input_reserved_system_key(VK_SPACE) && input_reserved_system_key(VK_TAB) &&
        input_reserved_system_key(VK_RETURN) && input_reserved_system_key(VK_ESCAPE) && !input_reserved_system_key('A'), 13);
    InputModifiers prior = {0}; InputEvent event = {0};
    for (uint32_t bits = 0; bits < 16; ++bits) {
        for (uint32_t caps = 0; caps < 2; ++caps) {
            memset(keys, 0, sizeof(keys));
            keys[VK_SHIFT] = bits & INPUT_SHIFT ? (SHORT)-32768 : 0;
            keys[VK_CONTROL] = bits & INPUT_CONTROL ? (SHORT)-32768 : 0;
            keys[VK_MENU] = bits & INPUT_ALT ? (SHORT)-32768 : 0;
            keys[bits & 1 ? VK_LWIN : VK_RWIN] = bits & INPUT_SUPER ? (SHORT)-32768 : 0;
            keys[VK_CAPITAL] = (SHORT)caps; calls = 0;
            require(input_modifiers_change(fake_state, &prior, 1, &event) == 1 && calls == 6 &&
                event.kind == INPUT_MODIFIERS_SYNC && event.modifiers == bits && event.scalar == caps &&
                !event.key && !event.repeat && !event.key_text.mode && !event.key_ticket.sequence, 4);
            InputEvent old = event;
            require(input_modifiers_change(fake_state, &prior, 0, &event) == 0 && !memcmp(&old, &event, sizeof(event)), 5);
            keys[VK_CAPITAL] ^= 1;
            require(input_modifiers_change(fake_state, &prior, 0, &event) == 1 &&
                event.kind == INPUT_MODIFIERS_CHANGED && event.modifiers == bits && event.scalar == (caps ^ 1), 6);
        }
    }
    keys[VK_LWIN] = keys[VK_RWIN] = (SHORT)-32768; keys[VK_SHIFT] = keys[VK_CONTROL] = keys[VK_MENU] = 0;
    require(input_modifiers_change(fake_state, &prior, 0, &event) == 1 && event.modifiers == INPUT_SUPER, 7);
    keys[VK_LWIN] = 0;
    require(!input_modifiers_change(fake_state, &prior, 0, &event), 8); // Right Win remains held.
    keys[VK_RWIN] = 0;
    require(input_modifiers_change(fake_state, &prior, 0, &event) == 1 && !event.modifiers, 9);
    InputEvent saved_event = event; InputModifiers saved_prior = prior;
    require(input_modifiers_change(NULL, &prior, 0, &event) == -1 && !memcmp(&saved_event, &event, sizeof(event)) &&
        !memcmp(&saved_prior, &prior, sizeof(prior)), 10);
    require(input_modifiers_change(fake_state, NULL, 0, &event) == -1 &&
        input_modifiers_change(fake_state, &prior, 0, NULL) == -1 && input_modifiers_change(fake_state, &prior, 2, &event) == -1, 11);
    prior.modifiers = INPUT_FUNCTION;
    require(input_modifiers_change(fake_state, &prior, 0, &event) == -1 && !memcmp(&saved_event, &event, sizeof(event)), 12);
    fprintf(stderr, "Native modifier packet checks passed with fake state: 32 snapshots, Caps Lock, left/right aggregate, duplicate suppression, explicit focus sync, atomic rejection and no text/ticket\n");
    return 0;
}
