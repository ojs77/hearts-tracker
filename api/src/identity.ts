/** A person as a sign-in provider knows them. It never holds an email address. */
export type ProviderIdentity = Readonly<{ provider: string; subject: string; displayName: string | null }>;

/** What the API tells a signed-in person about their own account. */
export type Account = Readonly<{ id: string; provider: string; displayName: string | null; playerId: string | null }>;
