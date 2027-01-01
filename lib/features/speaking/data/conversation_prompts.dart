import '../../practice/domain/learning_level.dart';
import '../domain/speaking_models.dart';

/// Twenty-four curated everyday conversation prompts covering practical
/// speaking scenarios evenly across Beginner, Intermediate, and Advanced levels
/// (8 Beginner, 8 Intermediate, 8 Advanced).
const List<SpeakingExercise> kConversationPrompts = [
  SpeakingExercise(
    id: 'conv_001',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.beginner,
    title: 'Introducing yourself',
    targetText:
        'Introduce yourself to someone you are meeting for the first time.',
    instruction:
        'Share your name, what you do, and one thing you enjoy learning.',
    sampleResponse: 'Hi, my name is Aarav. I am studying computer science, and I enjoy practicing spoken English every morning.',
  ),
  SpeakingExercise(
    id: 'conv_002',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.beginner,
    title: 'Daily routine',
    targetText: 'Describe your typical morning and evening routine.',
    instruction: 'Mention three or four regular habits using clear time words like first, then, and finally.',
    sampleResponse: 'I usually wake up at seven, have breakfast, and review ten vocabulary words before work. In the evening, I read for twenty minutes.',
  ),
  SpeakingExercise(
    id: 'conv_003',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.beginner,
    title: 'Hobbies',
    targetText: 'Talk about a hobby you enjoy during your free time.',
    instruction: 'Say what the hobby is, how often you do it, and why it relaxes or inspires you.',
    sampleResponse: 'In my free time, I enjoy cooking simple meals for my family. It helps me unwind after a busy week.',
  ),
  SpeakingExercise(
    id: 'conv_004',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.intermediate,
    title: 'Studies',
    targetText: 'Explain a subject or skill you are currently studying.',
    instruction: 'Describe what makes it interesting and one challenge you are working through.',
    sampleResponse: 'I am studying mobile app development right now. Building clear user flows is rewarding, though testing edge cases takes patience.',
  ),
  SpeakingExercise(
    id: 'conv_005',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.beginner,
    title: 'Asking for directions',
    targetText:
        'Ask a passerby politely how to reach the nearest train station.',
    instruction: 'Start with a polite greeting, ask clearly for the route, and thank the person.',
    sampleResponse: 'Excuse me, could you tell me the quickest way to the nearest train station from here? Thank you for your help.',
  ),
  SpeakingExercise(
    id: 'conv_006',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.beginner,
    title: 'Ordering food',
    targetText: 'Order a meal and a drink politely at a cafe or restaurant.',
    instruction: 'State your order clearly and ask one simple question about the menu or timing.',
    sampleResponse: 'Hello, I would like a vegetable sandwich and a warm lemon tea, please. Could you tell me if the bread is toasted?',
  ),
  SpeakingExercise(
    id: 'conv_007',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.intermediate,
    title: 'Personal interests',
    targetText:
        'Talk about a book, podcast, or topic that holds your interest.',
    instruction: 'Summarize what drew you to it and mention one idea you found memorable.',
    sampleResponse: 'I recently listened to a podcast about habit formation. I liked the idea that tiny consistent steps beat sudden intense effort.',
  ),
  SpeakingExercise(
    id: 'conv_008',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.intermediate,
    title: 'Hometown',
    targetText: 'Describe your hometown to a visitor planning a short trip.',
    instruction: 'Highlight the atmosphere, one place worth visiting, and a local food or tradition.',
    sampleResponse: 'My hometown is calm and welcoming, with tree-lined streets and a busy morning market. Visitors usually enjoy the park near the lake.',
  ),
  SpeakingExercise(
    id: 'conv_009',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.advanced,
    title: 'Future goals',
    targetText:
        'Discuss one personal or professional goal for the next two years.',
    instruction: 'Explain why this goal matters to you and outline two concrete steps toward it.',
    sampleResponse: 'Over the next two years, I aim to speak confidently in international meetings. I plan to practice daily aloud and seek constructive feedback.',
  ),
  SpeakingExercise(
    id: 'conv_010',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.advanced,
    title: 'Memorable experiences',
    targetText:
        'Share a memorable experience that taught you an important lesson.',
    instruction: 'Briefly set the scene, explain what happened, and reflect on what you learned.',
    sampleResponse: 'My first group presentation felt daunting, yet careful preparation helped me stay composed. That experience taught me the value of calm pacing.',
  ),
  // Additional Beginner (3 -> 8 total)
  SpeakingExercise(
    id: 'conv_011',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.beginner,
    title: 'Talking about the weather',
    targetText: 'Tell a friend what the weather is like today and what you plan to wear.',
    instruction:
        'Use two simple weather words and mention one outdoor or indoor plan.',
    sampleResponse: 'It is warm and breezy today, so I am wearing a light cotton shirt. I might walk in the park after lunch.',
  ),
  SpeakingExercise(
    id: 'conv_012',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.beginner,
    title: 'Weekend plans',
    targetText: 'Share two simple things you hope to do this coming weekend.',
    instruction: 'Use future phrases like I am going to or I plan to.',
    sampleResponse: 'This weekend, I plan to visit my grandparents on Saturday. On Sunday, I am going to organize my desk and rest.',
  ),
  SpeakingExercise(
    id: 'conv_013',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.beginner,
    title: 'Describing a family member',
    targetText:
        'Describe one person in your family and what you admire about them.',
    instruction: 'Mention their role, one friendly trait, and something you do together.',
    sampleResponse: 'My older sister is patient and organized. She helps me plan my study schedule whenever exams are near.',
  ),
  // Additional Intermediate (5 -> 8 total)
  SpeakingExercise(
    id: 'conv_014',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.intermediate,
    title: 'Learning a practical skill',
    targetText:
        'Describe how you learned a useful skill outside of school or work.',
    instruction: 'Mention how you started, what felt awkward at first, and how you practiced.',
    sampleResponse: 'I taught myself basic cooking by preparing one new recipe each Sunday. At first I struggled with timing, yet notes made it easier.',
  ),
  SpeakingExercise(
    id: 'conv_015',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.intermediate,
    title: 'Planning a short trip',
    targetText:
        'Explain how you would plan a relaxed two-day trip with friends.',
    instruction:
        'Cover transport, one shared activity, and keeping time flexible.',
    sampleResponse: 'I would book early morning transport and pick one main sight per day. Leaving free afternoons helps everyone enjoy the trip calmly.',
  ),
  SpeakingExercise(
    id: 'conv_016',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.intermediate,
    title: 'Handling a busy week',
    targetText: 'Talk about how you stay calm and organized during an unusually busy week.',
    instruction:
        'Name two habits that protect your focus and one thing you postpone.',
    sampleResponse: 'When my week gets crowded, I write down my top three priorities each morning and silence non-urgent alerts until lunch.',
  ),
  SpeakingExercise(
    id: 'conv_017',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.intermediate,
    title: 'Comparing city and quiet life',
    targetText: 'Compare living in a lively city with living in a smaller, quieter town.',
    instruction: 'Give one fair strength of each place and explain where you feel most productive.',
    sampleResponse: 'Cities offer convenient services and varied events, while smaller towns feel calmer and less rushed. I focus best in quiet neighborhoods near transit.',
  ),
  SpeakingExercise(
    id: 'conv_018',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.intermediate,
    title: 'Favorite tradition or festival',
    targetText: 'Explain a local celebration or family tradition to someone unfamiliar with it.',
    instruction: 'Describe when it happens, what people do, and why it feels meaningful.',
    sampleResponse: 'Each autumn, my family gathers to cook festive dishes and light lamps outside our home. It is our favorite time to reconnect.',
  ),
  // Additional Advanced (6 -> 8 total)
  SpeakingExercise(
    id: 'conv_019',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.advanced,
    title: 'Changing an opinion',
    targetText: 'Discuss a view you changed after hearing stronger evidence or another perspective.',
    instruction: 'State what you used to think, what shifted your thinking, and what you concluded.',
    sampleResponse: 'I once believed longer study hours guaranteed better results, yet spaced review proved far more reliable. Now I value steady recall over cramming.',
  ),
  SpeakingExercise(
    id: 'conv_020',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.advanced,
    title: 'Technology and attention',
    targetText: 'Reflect on how digital tools help your focus and how they sometimes undermine it.',
    instruction:
        'Balance concrete benefits with one boundary you enforce consistently.',
    sampleResponse: 'Shared calendars and quick notes streamline collaboration, yet constant notifications fragment deep thought. Checking messages in batches restores concentration.',
  ),
  SpeakingExercise(
    id: 'conv_021',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.advanced,
    title: 'Giving honest advice gently',
    targetText: 'Explain how you would give honest advice to a close friend making a risky choice.',
    instruction: 'Focus on empathy, clear reasoning, and respecting their final decision.',
    sampleResponse: 'I would acknowledge their excitement first, share my specific concern without judgment, and remind them that I support their final choice.',
  ),
  SpeakingExercise(
    id: 'conv_022',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.advanced,
    title: 'Role of public spaces',
    targetText: 'Why do accessible libraries, parks, and community centers matter in modern cities?',
    instruction:
        'Connect shared spaces to learning, well-being, and social trust.',
    sampleResponse: 'Free public spaces invite people of different backgrounds to learn and unwind together. They make dense cities healthier and far more welcoming.',
  ),
  SpeakingExercise(
    id: 'conv_023',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.advanced,
    title: 'Balancing speed and quality',
    targetText: 'How do you decide when to polish something carefully and when to share a rough draft?',
    instruction: 'Describe the stakes, audience, and feedback cycle that guide your decision.',
    sampleResponse: 'Early drafts benefit from fast feedback before effort hardens assumptions. Once a direction is validated, careful polishing protects trust.',
  ),
  SpeakingExercise(
    id: 'conv_024',
    type: SpeakingExerciseType.conversation,
    difficulty: LearningLevel.advanced,
    title: 'Defining meaningful progress',
    targetText: 'What makes progress feel sustainable and meaningful rather than just busy?',
    instruction:
        'Contrast visible activity with lasting outcomes and personal growth.',
    sampleResponse: 'Staying busy can hide a lack of direction. Meaningful progress shows up in clearer habits, stronger judgment, and steady improvement over months.',
  ),
];
