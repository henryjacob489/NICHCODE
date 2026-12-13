/// The 2025 NERDC curriculum structure ("Nigeria New Education Curriculum,
/// 2025", NERDC). Subject lists are taken verbatim from the scheme of work in
/// that document, which is the source of truth for what a class offers and for
/// the week-by-week topics the AI Studio generates against.
///
/// Pure Dart (no Flutter imports) so it is unit-testable and can be shared with
/// the backend.
library;

/// Every JSS and SSS student offers one trade subject. The six are the same at
/// both levels, so a school only needs to switch on the ones it actually runs.
const List<String> tradeSubjects = [
  'Solar Photovoltaic Installation and Maintenance',
  'Fashion Design and Garment Making',
  'Livestock Farming',
  'Beauty and Cosmetology',
  'Computer Hardware and GSM Repairs',
  'Horticulture and Crop Production',
];

/// JSS 1, JSS 2 and JSS 3 offer the same 13 subjects in the 2025 curriculum.
const List<String> jssSubjects = [
  'English Studies',
  'Mathematics',
  'Physical and Health Education',
  'Christian Religious Studies',
  'Islamic Studies',
  'Nigerian History',
  'Social and Citizenship Studies',
  'Cultural and Creative Arts (CCA)',
  'French',
  'Intermediate Science',
  'Digital Technologies',
  'Business Studies',
];

/// The full JSS list, with the six trade subjects spelled out so a teacher can
/// be assigned the one they actually teach.
const List<String> jssCatalogue = [...jssSubjects, ...tradeSubjects];

/// SS 1, SS 2 and SS 3 offer the same 22 subjects, plus one trade subject.
const List<String> sssSubjects = [
  'English Language',
  'General Mathematics',
  'Citizenship and Heritage Studies',
  'Digital Technologies',
  'Biology',
  'Chemistry',
  'Physics',
  'Agriculture',
  'Further Mathematics',
  'Foods & Nutrition',
  'Geography',
  'Technical Drawing',
  'Nigerian History',
  'Government',
  'Christian Religious Studies',
  'Visual Arts',
  'Literature in English',
  'Catering Craft',
  'Accounting',
  'Commerce',
  'Marketing',
  'Economics',
];

/// The full SSS list, with the six trade subjects spelled out.
const List<String> sssCatalogue = [...sssSubjects, ...tradeSubjects];

/// Primary subjects are not in the 2025 JSS/SSS scheme of work; the school's
/// own list applies. Kept here so every level has one source of truth.
const List<String> primarySubjects = [
  'Mathematics',
  'English Studies',
  'Basic Science and Technology',
  'National Values Education',
];

const List<String> terms = ['First Term', 'Second Term', 'Third Term'];

/// In the 2025 scheme week 5 is the mid-term examination and the terminal
/// examination closes the term, so a term has 12 teaching weeks plus exams.
const int midTermWeek = 5;
const int weeksPerTerm = 13;
