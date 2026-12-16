// Sidebar menu and routes. To add a page:
//   1. create js/pages/<id>.js exporting `title` and `render(el, ctx)`
//   2. add an item below (optionally `detail: '<module>'` for #/<id>/<param> routes)
export const NAV = [
  { section: 'Overview', items: [
    { id: 'dashboard', label: 'Dashboard', icon: 'grid' },
  ] },
  { section: 'People', items: [
    { id: 'users', label: 'Users', icon: 'users', detail: 'user' },
    { id: 'inbox', label: 'Inbox', icon: 'inbox', detail: 'message' },
  ] },
  { section: 'Revenue', items: [
    { id: 'payments', label: 'Payments', icon: 'card' },
  ] },
  { section: 'Content', items: [
    { id: 'decks', label: 'Decks', icon: 'layers' },
    { id: 'groups', label: 'Study groups', icon: 'chat' },
    { id: 'posts', label: 'Threads', icon: 'activity' },
    { id: 'chats', label: 'Chats & stories', icon: 'inbox' },
    { id: 'practice', label: 'Practice', icon: 'target' },
    { id: 'schedules', label: 'Scheduled decks', icon: 'clock' },
  ] },
  { section: 'AI', items: [
    { id: 'ai', label: 'AI usage', icon: 'spark' },
  ] },
  { section: 'System', items: [
    { id: 'system', label: 'System health', icon: 'server' },
  ] },
];

export const DEFAULT_ROUTE = 'dashboard';

export function findNav(id) {
  for (const s of NAV) for (const it of s.items) if (it.id === id) return it;
  return null;
}
