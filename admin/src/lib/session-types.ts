// Admin list type -> stored session_type values (the app writes voice_call/video_call; legacy rows use call/video).
export const SESSION_TYPES: Record<string, string[]> = {
  chat: ['chat'], call: ['voice_call', 'call', 'voice', 'audio_call'], video: ['video_call', 'video'],
};
