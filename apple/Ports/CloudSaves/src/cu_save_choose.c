#include "CUSaveSnapshot.h"

#include <string.h>

static bool same(const char *a, const char *b) { return a && b && strcmp(a, b) == 0; }

CUSaveAction cu_save_choose(const char *local, bool has_local, const char *remote, const char *base) {
    if (!remote) return has_local ? CU_SAVE_ACTION_UPLOAD : CU_SAVE_ACTION_CURRENT;
    if (same(local, remote)) return CU_SAVE_ACTION_CURRENT;
    if ((!base && !has_local) || same(local, base)) return CU_SAVE_ACTION_DOWNLOAD;
    if (has_local && same(remote, base)) return CU_SAVE_ACTION_UPLOAD;
    return CU_SAVE_ACTION_CHOOSE;
}

bool cu_cloud_saves_signing_allows(bool simulator, bool simulator_allowed, bool has_profile,
                                   bool profile_lists_container) {
    if (has_profile) return profile_lists_container;
    return !simulator || simulator_allowed;
}

CUSaveOffer cu_save_offer(bool has_local, bool fresh_start, bool can_restore, bool record_has_saves,
                          bool record_erased) {
    if (has_local || fresh_start || !can_restore || record_erased) return CU_SAVE_OFFER_NONE;
    return record_has_saves ? CU_SAVE_OFFER_RECORD : CU_SAVE_OFFER_NONE;
}

CUSaveBase cu_save_base(const char *remote, const char *base, const char *uploading) {
    if (!uploading || (!remote && !base) || same(remote, base)) return CU_SAVE_BASE_LAST_SYNC;
    return same(remote, uploading) ? CU_SAVE_BASE_UPLOAD : CU_SAVE_BASE_UNKNOWN;
}

CUSaveStep cu_save_step(CUSaveSyncState s) {
    const bool unseen_erase = s.erased_at > 0 && s.erased_at > s.seen_erased_at;
    if (s.remote && !same(s.local, s.remote)) {
        if (unseen_erase) return s.has_local ? CU_SAVE_STEP_ASK_ERASE : CU_SAVE_STEP_TAKE_ERASE;
        if (s.record_is_erase && !s.has_local && same(s.remote, s.base)) return CU_SAVE_STEP_REPUBLISH_ERASE;
    }
    switch (cu_save_choose(s.local, s.has_local, s.remote, s.base)) {
        case CU_SAVE_ACTION_CURRENT: return CU_SAVE_STEP_CURRENT;
        case CU_SAVE_ACTION_UPLOAD: return CU_SAVE_STEP_UPLOAD;
        case CU_SAVE_ACTION_DOWNLOAD: return CU_SAVE_STEP_DOWNLOAD;
        case CU_SAVE_ACTION_CHOOSE: break;
    }
    return s.merges && !s.record_is_erase && !unseen_erase ? CU_SAVE_STEP_MERGE : CU_SAVE_STEP_CHOOSE;
}

CUPromptMove cu_prompt_step(int count, int highlighted, int cancel, unsigned pressed) {
    CUPromptMove move = {highlighted >= 0 && highlighted < count ? highlighted : -1, -1};
    if (count <= 0) return (CUPromptMove){-1, -1};
    if (pressed & CU_PROMPT_KEY_CANCEL) {
        if (cancel >= 0 && cancel < count) move.choose = cancel;
        return move;
    }
    if (pressed & CU_PROMPT_KEY_CHOOSE) {
        if (move.highlight >= 0) move.choose = move.highlight;
        else if (count == 1) move.choose = 0;
        else move.highlight = 0;
        return move;
    }
    const bool next = pressed & CU_PROMPT_KEY_NEXT, previous = pressed & CU_PROMPT_KEY_PREVIOUS;
    if (next == previous) return move;   // neither, or both at once
    if (move.highlight < 0) move.highlight = next ? 0 : count - 1;
    else move.highlight = (move.highlight + (next ? 1 : count - 1)) % count;
    return move;
}

void cu_prompt_screen_order(const bool *is_cancel, int count, int *order) {
    int cancels = 0, n = 0;
    for (int i = 0; i < count; ++i) cancels += is_cancel[i] ? 1 : 0;
    if (count == 2 && cancels == 1) {
        order[0] = is_cancel[0] ? 0 : 1;
        order[1] = 1 - order[0];
        return;
    }
    for (int i = 0; i < count; ++i) if (!is_cancel[i]) order[n++] = i;
    for (int i = 0; i < count; ++i) if (is_cancel[i]) order[n++] = i;
}
