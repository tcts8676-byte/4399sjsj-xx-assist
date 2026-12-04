'use strict';

const { load: loadBase, save: saveBase } = require('./accounts.js');

// 扩展账号数据结构
// 基础字段: { Username, Password, Note }
// 扩展字段: TeamGroup, TeamSoulPosition

function migrateAccount(account) {
    // 确保账号有扩展字段
    if (!account) return account;

    // 如果没有TeamGroup字段，添加默认值
    if (account.TeamGroup === undefined) {
        account.TeamGroup = '';
    }

    // 如果没有TeamSoulPosition字段，添加默认值1
    if (account.TeamSoulPosition === undefined) {
        account.TeamSoulPosition = 1;
    }

    // 确保TeamSoulPosition在1-4范围内
    if (account.TeamSoulPosition < 1 || account.TeamSoulPosition > 4) {
        account.TeamSoulPosition = 1;
    }

    return account;
}

function load() {
    const accounts = loadBase();
    return accounts.map(migrateAccount);
}

function save(accounts) {
    // 保存前确保所有账号都有正确的扩展字段
    const migratedAccounts = accounts.map(migrateAccount);
    return saveBase(migratedAccounts);
}

// 组队分组相关函数
function getTeamGroups(accounts) {
    const groups = new Set();
    accounts.forEach(acc => {
        if (acc.TeamGroup && acc.TeamGroup.trim()) {
            groups.add(acc.TeamGroup.trim());
        }
    });
    return Array.from(groups).sort();
}

function getAccountsByTeamGroup(accounts, group) {
    if (!group) return [];
    return accounts.filter(acc => acc.TeamGroup && acc.TeamGroup.trim() === group.trim());
}

// 获取有效组队分组（至少有1个账号的分组）
function getValidTeamGroups(accounts) {
    const groups = {};
    accounts.forEach(acc => {
        if (acc.TeamGroup && acc.TeamGroup.trim()) {
            const group = acc.TeamGroup.trim();
            if (!groups[group]) {
                groups[group] = [];
            }
            groups[group].push(acc);
        }
    });

    // 只返回至少有1个账号的分组
    return Object.keys(groups).filter(group => groups[group].length > 0).sort();
}

// 创建组队计划
function createTeamPlan(accounts) {
    const plan = {};
    const groups = {};

    // 按分组组织账号
    accounts.forEach(acc => {
        if (acc.TeamGroup && acc.TeamGroup.trim()) {
            const group = acc.TeamGroup.trim();
            if (!groups[group]) {
                groups[group] = [];
            }
            groups[group].push(acc);
        }
    });

    // 为每个分组创建组队
    Object.keys(groups).forEach(group => {
        const groupAccounts = groups[group];

        // 按出战武魂位置排序
        groupAccounts.sort((a, b) => a.TeamSoulPosition - b.TeamSoulPosition);

        // 每3个账号一组（组队副本最多3人）
        for (let i = 0; i < groupAccounts.length; i += 3) {
            const team = groupAccounts.slice(i, i + 3);
            if (team.length > 0) {
                if (!plan[group]) {
                    plan[group] = [];
                }
                plan[group].push(team);
            }
        }
    });

    return plan;
}

// 获取账号的组队信息
function getAccountTeamInfo(accounts, username) {
    const account = accounts.find(acc => acc.Username === username);
    if (!account || !account.TeamGroup) {
        return null;
    }

    const group = account.TeamGroup.trim();
    const groupAccounts = getAccountsByTeamGroup(accounts, group);

    // 按出战武魂位置排序
    const sortedAccounts = groupAccounts.sort((a, b) => a.TeamSoulPosition - b.TeamSoulPosition);

    // 找到当前账号在组内的位置
    const accountIndex = sortedAccounts.findIndex(acc => acc.Username === username);
    if (accountIndex === -1) {
        return null;
    }

    // 计算当前账号所在的队伍（每3人一队）
    const teamIndex = Math.floor(accountIndex / 3);
    const teamStart = teamIndex * 3;
    const teamMembers = sortedAccounts.slice(teamStart, teamStart + 3);

    return {
        group: group,
        soulPosition: account.TeamSoulPosition,
        teamIndex: teamIndex + 1,
        teamMembers: teamMembers,
        isTeamLeader: accountIndex % 3 === 0, // 每队的第一个账号是队长
        teamSize: teamMembers.length
    };
}

module.exports = {
    load,
    save,
    getTeamGroups,
    getAccountsByTeamGroup,
    getValidTeamGroups,
    createTeamPlan,
    getAccountTeamInfo,
    migrateAccount
};