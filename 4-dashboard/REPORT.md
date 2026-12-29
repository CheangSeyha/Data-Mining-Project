# Person 4 — Dashboard and prediction

## Report section

### Dashboard design

Describe the Metabase dashboard, city/date filters, KPI definitions, chart
choices, units, and the complete-day rule used by the daily trend.

### Findings from real data

- **Period and cities covered:** [Fill after loading verified real mart data.]
- **Average PM2.5 and unhealthy city-hours:** [Fill from the real dashboard.]
- **Highest-average city and daily/hourly patterns:** [Fill from real data.]
- **Wind and rainy/dry comparison:** [Fill from real data; describe association,
  not causation.]
- **Limitations and missing/incomplete data:** [Fill after checking real data.]

Do not fill this section with sample-data insights. `shared/sample/mart.sql`
contains fake data.

### Prediction evaluation

- **Chronological train/test date boundary:** [Fill from a real-data run.]
- **Test city-days:** [Fill from a real-data run.]
- **Linear-model MAE:** [Fill from a real-data run.]
- **Tomorrow = today baseline MAE:** [Fill from a real-data run.]
- **Conclusion:** [State plainly whether the model beats the baseline.]
- **Limitations:** [Discuss data coverage and the simple lag/rolling-mean model.]

Do not claim model performance from the fake sample.

## Slide outline

1. **Dashboard purpose:** when and where air is unhealthy; data scope and units.
2. **Dashboard tour:** KPI definitions, city/date filters, and chart screenshots.
3. **Real-data findings:** [Placeholder — add only after real data is loaded.]
4. **Prediction:** chronological evaluation, both MAEs, conclusion, and
   limitations [Placeholder — use real data only.]
5. **Caveats:** incomplete days are excluded from the trend/prediction;
   association is not causation.
