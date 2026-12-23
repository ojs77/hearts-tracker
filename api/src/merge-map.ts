/** What the public sees of the merges, without any storage. */
export type Merge = Readonly<{ id: string; from: string; into: string }>;

/** Follows chains, so that each `into` is a player that is not merged. The merges hold no circle. */
export function toLastPlayer(merges: readonly Merge[]): Merge[] {
  const next = new Map(merges.map((merge) => [merge.from, merge.into]));
  const last = (player: string): string => (next.has(player) ? last(next.get(player)!) : player);
  return merges.map((merge) => ({ id: merge.id, from: merge.from, into: last(merge.into) }));
}
