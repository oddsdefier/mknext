/**
 * Shared deterministic prose patterns for Oxlint (`anti-slop/no-ai-prose-tells`).
 */
export const SHARED_AI_PROSE_PATTERNS = [
  {
    id: 'curlyQuote',
    ruleId: 19,
    label: 'curly quote',
    pattern: /[‘’“”]/u,
    requireWhitespaceInCode: false,
  },
  {
    id: 'decorativeEmoji',
    ruleId: 18,
    label: 'decorative emoji',
    pattern: /\p{Emoji_Presentation}/u,
    requireWhitespaceInCode: false,
  },
  {
    id: 'aiVocabulary',
    ruleId: 7,
    label: 'AI vocabulary',
    pattern:
      /\b(?:additionally|crucial|crucially|delve|delves|delving|enhance|enhances|enhanced|enhancing|foster|fosters|fostering|landscape|pivotal|showcase|showcases|showcasing|testament|underscore|underscores|underscoring|vibrant)\b/iu,
    requireWhitespaceInCode: true,
  },
  {
    id: 'fillerLinkingVerb',
    ruleId: 8,
    label: 'filler linking verb',
    pattern: /\b(?:serves as|stands as|boasts)\b/iu,
    requireWhitespaceInCode: false,
  },
  {
    id: 'chatbotPhrase',
    ruleId: 20,
    label: 'chatbot phrase',
    pattern: /\b(?:I hope this helps|Let me know if|feel free to|happy to help)\b/iu,
    requireWhitespaceInCode: false,
  },
  {
    id: 'fillerPhrase',
    ruleId: 23,
    label: 'filler phrase',
    pattern:
      /\b(?:in order to|it is important to note|it should be noted|please note that|due to the fact that|at this point in time|for the purpose of)\b/iu,
    requireWhitespaceInCode: false,
  },
  {
    id: 'corporateVerb',
    ruleId: 31,
    label: 'corporate verb',
    pattern:
      /\b(?:utilize|utilizes|utilized|utilizing|leverage|leverages|leveraged|leveraging)\b/iu,
    requireWhitespaceInCode: false,
  },
];

/** Prose em-dash pattern for code strings; allows standalone `'—'` empty-cell placeholders. */
export const CODE_PROSE_EM_DASH_PATTERN = /[A-Za-z0-9]\s*—\s*[A-Za-z0-9]/u;
