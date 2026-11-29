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
    id: 'poop',
    asset: 'assets/reactions/poop.svg',
    label: 'Poop',
  ),
  Reaction(
    id: 'scream',
    asset: 'assets/reactions/scream.svg',
    label: 'Scream',
  ),
  Reaction(
    id: 'eyes',
    asset: 'assets/reactions/eyes.svg',
    label: 'Eyes',
  ),
  Reaction(
    id: 'fire',
    asset: 'assets/reactions/fire.svg',
    label: 'Fire',
  ),
  Reaction(
    id: 'heart',
    asset: 'assets/reactions/heart.svg',
    label: 'Heart',
  ),
];

Reaction? reactionById(String id) {
  for (final reaction in kReactions) {
    if (reaction.id == id) return reaction;
  }
  return null;
}
