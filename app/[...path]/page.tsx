import { redirect } from 'next/navigation';
import Workspace from '../workspace';
import GuestWorkspace from '../../components/guest/guest-workspace';
import PublicPage, { PublicSharePage } from '../public-page';
import { chatGPTSignInPath, getChatGPTUser, requireChatGPTUser } from '../chatgpt-auth';

export const dynamic = 'force-dynamic';

type PageProps = {
  params: Promise<{ path: string[] }>;
  searchParams?: Promise<Record<string, string | string[] | undefined>>;
};

export default async function Page({ params, searchParams }: PageProps) {
  const { path } = await params;
  const pathname = '/' + path.map(encodeURIComponent).join('/');
  const user = await getChatGPTUser();

  // Public links keep working without exposing the authenticated workspace shell.
  if (!user && path[0] === 'share' && path.length === 2) return <PublicSharePage token={path[1]} signedIn={false} />;
  if (!user && ['about', 'privacy', 'terms', 'faq', 'help', 'docs'].includes(path[0]) && path.length === 1) {
    return <PublicPage page={path[0] === 'about' ? 'about' : path[0] === 'privacy' ? 'privacy' : path[0] === 'terms' ? 'terms' : 'faq'} />;
  }
  if (!user && path.length === 1 && path[0] === 'chat') {
    const source = (await searchParams)?.utm_source;
    const kakaoEntry = typeof source === 'string' && source.trim().toLowerCase() === 'kakao';
    return <GuestWorkspace signInHref={chatGPTSignInPath('/chat')} kakaoEntry={kakaoEntry} />;
  }
  if (['login', 'signup', 'auth', 'forgot-password'].includes(path[0]) && path.length === 1) {
    redirect(user ? '/chat' : chatGPTSignInPath('/chat'));
  }
  if (!user) await requireChatGPTUser(pathname);
  return <Workspace />;
}
