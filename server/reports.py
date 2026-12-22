"""For the app's owner: read reports and act on them. Uses DATABASE_URL, like app.py.

  python reports.py              list open reports
  python reports.py done 3       close report 3
  python reports.py remove 3     take the person in report 3 out of their group, erase their words, and close it
"""
import sys

from sqlalchemy import select

from app import create_app, default_url
from db import members, reports


def main(args):
    app = create_app(default_url())
    with app.state.engine.begin() as c:
        if args:
            action, number = args[0], int(args[1])
            report = c.execute(select(reports).where(reports.c.id == number)).first()
            if action not in ("done", "remove") or not report:
                sys.exit(__doc__ if report else "There is no report with that number.")
            if action == "remove" and c.scalar(select(members.c.left_at).where(members.c.id == report.member_id)) is None:
                app.state.remove_member(c, report.member_id)
            c.execute(reports.update().where(reports.c.id == number).values(open=False))
            return print("Done.")
        rows = c.execute(select(reports).where(reports.c.open.is_(True)).order_by(reports.c.id)).all()
        print("\n\n".join(f"#{r.id}  {r.made_at:%Y-%m-%d %H:%M} UTC  {r.reason}  (person {r.member_id}, group {r.group_id})\n{r.seen}" for r in rows)
              or "No open reports.")


if __name__ == "__main__":
    main(sys.argv[1:])
