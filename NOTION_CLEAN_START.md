# CLEAN NOTION DASHBOARD - Start Fresh

## 🎯 Start Here

### **Step 1: Create New Database (2 minutes)**

1. Go to [notion.so](https://notion.so)
2. Create new page: `A.C.T.I.V.E Dashboard`
3. Click `/` → type `Table` → press Enter
4. Delete all default columns **EXCEPT** "Name"
5. You should have: **Just "Name" column**

---

### **Step 2: Import CSV (2 minutes)**

1. Open `notion_clean_dashboard.csv` from repo
2. Copy ALL content (Cmd+A → Cmd+C)
3. Go to your Notion table
4. Click the table menu (...) → **Import**
5. Paste CSV and click **Upload**

✅ **Done!** You now have 35 clean tasks with proper columns

---

### **Step 3: Auto-Adjust Columns**

After import, Notion creates:
- ✅ Task Name
- ✅ Assigned To
- ✅ Due Date
- ✅ Status
- ✅ Priority
- ✅ Module
- ✅ Week (automatically shows which week each task belongs to)

That's it! Keep it simple.

---

## 🎯 Create 2 Simple Views

### **View 1: "Sprint Board" (Kanban)**
1. Click `+ Add a view`
2. Choose **Board**
3. Group by: **Status**
4. You get: `Not Started` | `In Progress` | `Done`

### **View 2: "My Tasks" (Filter)**
1. Click `+ Add a view`
2. Choose **Table**
3. Filter: `Assigned To` = `[Your Person]`
4. Sort by: `Due Date` (ascending)

### **View 3: "THIS WEEK'S FOCUS" (Auto-Updates!)**
1. Click `+ Add a view`
2. Choose **Table**
3. Filter: `Week` = `Week 1` (or current week)
4. Sort by: `Assigned To`
5. Update the filter each week to show the current week's tasks

**Pro tip:** The `Week` property auto-updates based on due dates, so you can create this same view and just change the filter to `Week 2`, `Week 3`, etc. each Sunday!

---

## � THIS WEEK'S FOCUS (Mar 8-15)

**Everyone:**
- ✅ Create datasources (abstract interfaces)
- ✅ Build models for your feature module
- ✅ Deadline: **Sunday, Mar 15**

**Person 1 (AR):** ArDatasource + ArAnchorModel  
**Person 2 (Companion):** CompanionDatasource + CompanionResponseModel  
**Person 3 (Voice + Profile):** VoiceDatasource + AudioModel + UserProfileDatasource + UserModel  
**Person 4 (Navigation + UI):** NavigationDatasource + POIModel  

**Done by Friday 5pm?** → Slack thumbs up 👍

---

## 📅 Important Dates

```
Mar 8-15         → SPRINT 1: Datasources & Models
Mar 15-22        → SPRINT 2: Repositories & Widgets
Mar 22-29        → SPRINT 3: Riverpod wiring
Mar 29-Apr 5     → SPRINT 4: First APIs
Apr 5-12         → SPRINT 5: More APIs + tests
Apr 12-19        → SPRINT 6: NASA-TLX + CI/CD
Apr 19-26        → SPRINT 7: Final QA
────────────────────────────────────
APR 1 (MID-DEMO) → Show working prototype ⭐
────────────────────────────────────
APR 30 (DELIVER) → Production ready ✅
```

---

## 👥 Per Person View

### **Create 4 Personal Filters (Optional)**

For each person:
1. Click `+ Add a view`
2. Name: `[Person 1] Tasks`
3. Filter: `Assigned To` = `Person 1`
4. Sort by: `Due Date`

Repeat for Persons 2, 3, 4

---

## 📊 Daily Workflow (Super Simple)

### **Monday 9:00 AM**
- Open "Sprint Board"
- Drag tasks to `In Progress`

### **Throughout Week**
- Update task status as you work
- `Not Started` → `In Progress` → `Done`

### **Friday 4:00 PM**
- Count done tasks
- Plan next week

---

## ⚡ That's It!

**Your dashboard now has:**
- ✅ 35 tasks (not 46, only essential ones)
- ✅ 2 main views (Kanban + Personal)
- ✅ Clear dates & priorities
- ✅ Clean columns (no clutter)

---

## 🆘 If Something's Wrong

**Tasks didn't import?**
→ Delete database, retry CSV import

**Columns not showing?**
→ They auto-create from CSV columns

**Can't find a task?**
→ Open "Sprint Board" view and search (Cmd+F)

**View not working?**
→ Delete view, recreate it

---

## 🚀 Next: Share with Team

1. Click **Share** (top right)
2. Set to **"Anyone with link can view"**
3. Share link: `https://notion.so/[your-board]`
4. Each person creates their personal filter

---

**Clean. Simple. Ready to ship. Let's go! 🎉**
