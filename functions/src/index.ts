/**
 * Cloud Functions de Zync. Usan el Admin SDK (no pasan por las reglas de
 * seguridad), así que cada función valida por sí misma quién la llama.
 */
export { deleteAccount } from './account';
export { mirrorPresence, onPrivacyChanged } from './presence';
export { onMessageCreated, onMessageUpdated } from './messages';
export { onChatCreated, onChatUpdated } from './groups';
export { onStoryDeleted, cleanupExpiredStories } from './stories';
export { onContactAdded } from './notifications';
export { aiAsk, aiLearn, aiRemember, transcribeVoice } from './ai/core';
