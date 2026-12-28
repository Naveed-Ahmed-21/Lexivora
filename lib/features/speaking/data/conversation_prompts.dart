import '../../practice/domain/learning_level.dart';
import '../domain/speaking_models.dart';

/// Ten curated everyday conversation prompts covering practical speaking
/// scenarios across Beginner, Intermediate, and Advanced levels.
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
];
