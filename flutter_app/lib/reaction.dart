/// A pixel-art reaction that can be toggled on a message.
class Reaction {
  final String id;
  final String asset;
  final String label;

  const Reaction({
    required this.id,
    required this.asset,
    required this.label,
  });
}

const kReactions = [
  Reaction(
    id: 'heart',
    asset: 'assets/reactions/heart.svg',
    label: 'Heart',
  ),
  Reaction(
    id: 'thumbs_up',
    asset: 'assets/reactions/thumbs_up.svg',
    label: 'Thumbs up',
  ),
  Reaction(
    id: 'laugh',
    asset: 'assets/reactions/laugh.svg',
    label: 'Laughing',
  ),
  Reaction(
    id: 'wow',
    asset: 'assets/reactions/wow.svg',
    label: 'Wow',
  ),
  Reaction(
    id: 'sad',
    asset: 'assets/reactions/sad.svg',
    label: 'Sad',
  ),
  Reaction(
    id: 'star',
    asset: 'assets/reactions/star.svg',
    label: 'Star',
  ),
];

Reaction? reactionById(String id) {
  for (final reaction in kReactions) {
    if (reaction.id == id) return reaction;
  }
  return null;
}
