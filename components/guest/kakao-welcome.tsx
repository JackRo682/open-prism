export const rentalQuestion = '장비를 6개월 쓸 확률은 40%, 18개월 쓸 확률은 60%예요. A는 월 4만 원, B는 월 3만 원에 설치비 9만 원이고, B만 1년 안에 반납하면 5만 원을 더 내요. 어느 쪽이 이득인가요?';

const rentalAnswer = [
  '기대 총비용은 A가 52만 8천 원, B가 설치비와 조기 반납 비용을 포함해 50만 6천 원이에요.',
  '6개월 뒤 반납할 확률이 40%라면, B가 평균 2만 2천 원 더 저렴해요.',
  '그 확률이 9/17(약 52.94%)을 넘으면 A가 더 저렴하고, 정확히 9/17이면 같아요.',
];

export function KakaoComposerHeading({ hasDraft, onUseQuestion }: { hasDraft: boolean; onUseQuestion: (question: string) => void }) {
  return (
    <div className="pg-kakao-compose-heading">
      <label htmlFor="pg-prompt">무료 모델로 내 질문하기</label>
      {!hasDraft && <button type="button" aria-controls="pg-prompt" onClick={() => onUseQuestion(rentalQuestion)}>예시 질문 넣기</button>}
    </div>
  );
}

export default function KakaoWelcome() {
  return (
    <section className="pg-kakao-welcome" aria-labelledby="pg-kakao-title">
      <div className="pg-kakao-example">
        <p className="pg-kakao-byline">GPT-6 Astra가 생성한 답변 예시</p>
        <h1 id="pg-kakao-title">월 1만 원 싼 렌털, 정말 더 저렴할까요?</h1>
        <blockquote className="pg-kakao-preview">{rentalAnswer[1]}</blockquote>
        <details className="pg-kakao-details">
          <summary>전체 질문과 답변 보기</summary>
          <div className="pg-kakao-full">
            <h2>질문</h2>
            <p>{rentalQuestion}</p>
            <h2>GPT-6 Astra의 답변</h2>
            {rentalAnswer.map(line => <p key={line}>{line}</p>)}
          </div>
        </details>
      </div>
    </section>
  );
}
