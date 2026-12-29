# 5. LLM news (bonus)

The LLM reads news headlines, extracts air quality events for our cities, and routes them to `silver.news_events` or `silver.news_rejects`.

- `news.sql`: tables, checks and `mart.v_news_events`
- `prompt.md`: the LLM prompt
- `workflow.json`: n8n workflow, no keys inside

- [ ] Run `news.sql`
- [ ] Import the workflow and add both credentials
- [ ] Run it and check the results
- [ ] Test the prompt on 25 hand-labeled headlines
- [ ] Publish the workflow
