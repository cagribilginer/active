#!/usr/bin/env python3
"""
Dynamically update THIS WEEK'S FOCUS in NOTION_CLEAN_START.md
based on current date and tasks from notion_clean_dashboard.csv
"""

import csv
from datetime import datetime, timedelta
from pathlib import Path

def get_current_sprint_dates():
    """Calculate current sprint start and end dates"""
    today = datetime.now().date()
    
    # Sprint Sundays: Mar 15, 22, 29, Apr 5, 12, 19, 26, May 3, etc.
    # Sprint structure: Sunday to Saturday (rolling weekly)
    
    # Define all sprint end dates (Sundays)
    sprint_ends = [
        datetime(2026, 3, 15).date(),   # Sprint 1
        datetime(2026, 3, 22).date(),   # Sprint 2
        datetime(2026, 3, 29).date(),   # Sprint 3
        datetime(2026, 4, 5).date(),    # Sprint 4
        datetime(2026, 4, 12).date(),   # Sprint 5
        datetime(2026, 4, 19).date(),   # Sprint 6
        datetime(2026, 4, 26).date(),   # Sprint 7
    ]
    
    # Find current sprint
    current_sprint_end = None
    for sprint_end in sprint_ends:
        if today <= sprint_end:
            current_sprint_end = sprint_end
            break
    
    if current_sprint_end is None:
        current_sprint_end = sprint_ends[-1]
    
    # Sprint starts 7 days before the Sunday end date (previous Monday)
    current_sprint_start = current_sprint_end - timedelta(days=6)
    
    return current_sprint_start, current_sprint_end

def read_csv_tasks(csv_path):
    """Read tasks from CSV by due date"""
    tasks_by_date = {}
    
    with open(csv_path, 'r') as f:
        reader = csv.DictReader(f)
        for row in reader:
            due_date = row['Due Date']
            if due_date not in tasks_by_date:
                tasks_by_date[due_date] = []
            tasks_by_date[due_date].append(row)
    
    return tasks_by_date

def format_focus_section(sprint_start, sprint_end, tasks):
    """Generate markdown for THIS WEEK'S FOCUS"""
    
    # Format dates nicely
    start_str = sprint_start.strftime("%b %d")
    end_str = sprint_end.strftime("%b %d")
    
    # Group tasks by person
    by_person = {}
    for task in tasks:
        person = task['Assigned To']
        if person not in by_person:
            by_person[person] = []
        by_person[person].append(task['Task Name'])
    
    # Build focus section
    lines = [
        "## 🔥 THIS WEEK'S FOCUS ({}-{})".format(start_str, end_str),
        "",
        "**Everyone:**",
        "- ✅ Work on your assigned tasks",
        "- ✅ Update status daily in Notion",
        "- ✅ Deadline: **Sunday, {}**".format(end_str),
        "",
    ]
    
    # Add per-person breakdown
    for i in range(1, 5):
        person_label = f"Person {i}"
        if person_label in by_person:
            tasks_list = by_person[person_label]
            lines.append(f"**{person_label}:**")
            for task in tasks_list:
                lines.append(f"- {task}")
            lines.append("")
    
    lines.append("**Done by Friday 5pm?** → Slack thumbs up 👍")
    lines.append("")
    
    return "\n".join(lines)

def update_markdown(md_path, new_focus_section):
    """Update NOTION_CLEAN_START.md with new focus section"""
    
    with open(md_path, 'r') as f:
        content = f.read()
    
    # Find and replace the THIS WEEK'S FOCUS section
    start_marker = "## 🔥 THIS WEEK'S FOCUS"
    end_marker = "## 📅 Important Dates"
    
    start_idx = content.find(start_marker)
    end_idx = content.find(end_marker)
    
    if start_idx == -1 or end_idx == -1:
        print("Error: Could not find focus section markers in markdown")
        return False
    
    # Replace the section
    new_content = content[:start_idx] + new_focus_section + end_marker + content[end_idx + len(end_marker):]
    
    with open(md_path, 'w') as f:
        f.write(new_content)
    
    return True

def main():
    # Get paths
    repo_root = Path(__file__).parent.parent
    csv_path = repo_root / "notion_clean_dashboard.csv"
    md_path = repo_root / "NOTION_CLEAN_START.md"
    
    # Calculate sprint dates
    sprint_start, sprint_end = get_current_sprint_dates()
    print(f"📅 Current Sprint: {sprint_start} → {sprint_end}")
    
    # Read tasks
    tasks_by_date = read_csv_tasks(csv_path)
    
    # Get tasks for this sprint
    sprint_end_str = sprint_end.strftime("%Y-%m-%d")
    current_tasks = tasks_by_date.get(sprint_end_str, [])
    
    if not current_tasks:
        print(f"⚠️  No tasks found for sprint ending {sprint_end_str}")
        return
    
    print(f"✅ Found {len(current_tasks)} tasks for this sprint")
    
    # Generate focus section
    focus_section = format_focus_section(sprint_start, sprint_end, current_tasks)
    
    # Update markdown
    if update_markdown(md_path, focus_section):
        print(f"✅ Updated {md_path}")
        print("\n" + focus_section)
    else:
        print("❌ Failed to update markdown")

if __name__ == "__main__":
    main()
