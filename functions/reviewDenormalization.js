// 리뷰 표시용 중복 저장 데이터 관리. Firebase 연결과 분리해 node --test로 검증한다.
// - 리뷰의 작성자 닉네임(authorNickname): 닉네임을 바꾸면 그 사람의 리뷰에도 반영
// - 책의 별점 집계(ratingSum, reviewCount): 리뷰가 생기거나 바뀌거나 지워지면 다시 계산
// 서버(관리자 권한)에서 실행되므로 보안 규칙(리뷰 닉네임 검사, books 수정 제한)의 영향을 받지 않는다.
const validId = (value) => typeof value === "string" && value.length > 0 &&
  value.length <= 1500 && !value.includes("/");
const validRating = (value) => typeof value === "number" && Number.isFinite(value) && value >= 0 && value <= 5;

function createReviewDenormalizationHandlers({ db }) {
  /**
   * 닉네임 변경 시 내 리뷰의 authorNickname 갱신
   * 이벤트 순서가 뒤바뀌어도 마지막 닉네임이 남도록, 이벤트 값이 아니라 지금 저장된 닉네임을 다시 읽어 쓴다.
   */
  async function userUpdated(event) {
    const userId = event.params?.userId;
    if (!validId(userId)) return;
    const before = event.data?.before?.data();
    const after = event.data?.after?.data();
    if (!after || before?.nickname === after.nickname) return;

    const user = await db.collection("users").doc(userId).get();
    const nickname = user.exists ? user.get("nickname") : undefined;
    if (typeof nickname !== "string" || !nickname.trim()) return;

    const reviews = await db.collection("reviews").where("userId", "==", userId).get();
    for (const review of reviews.docs) {
      if (review.get("authorNickname") === nickname) continue;
      await review.ref.update({ authorNickname: nickname });
    }
  }

  /**
   * 리뷰 작성·수정·삭제 시 책의 별점 합계와 리뷰 수를 다시 계산한다.
   * 이벤트가 중복 전달돼도 결과가 같도록 더하기·빼기 대신 그 책의 리뷰 전체로 다시 센다.
   * 닉네임만 바뀐 경우처럼 별점·책이 그대로면 계산하지 않는다.
   */
  async function reviewWritten(event) {
    const before = event.data?.before?.data();
    const after = event.data?.after?.data();
    if (before && after && before.bookId === after.bookId && before.rating === after.rating) return;

    const bookIds = new Set([before?.bookId, after?.bookId].filter(validId));
    for (const bookId of bookIds) await recalculateBookRating(bookId);
  }

  /** 책 하나의 별점 합계·리뷰 수 계산. 지워진 책 문서는 새로 만들지 않는다. */
  async function recalculateBookRating(bookId) {
    const reviews = await db.collection("reviews").where("bookId", "==", bookId).get();
    const ratings = reviews.docs.map((review) => review.get("rating")).filter(validRating);
    const bookRef = db.collection("books").doc(bookId);
    const book = await bookRef.get();
    if (!book.exists) return;
    await bookRef.update({
      ratingSum: ratings.reduce((sum, rating) => sum + rating, 0),
      reviewCount: ratings.length,
    });
  }

  return { userUpdated, reviewWritten, recalculateBookRating };
}

module.exports = { createReviewDenormalizationHandlers };
